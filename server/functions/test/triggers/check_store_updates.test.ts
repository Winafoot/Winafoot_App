import { describe, expect, it, vi } from "vitest";

vi.mock("firebase-functions/logger", () => ({ debug: vi.fn(), error: vi.fn(), info: vi.fn(), log: vi.fn(), warn: vi.fn() }));

import {
  isNewerVersion,
  parseAppleVersion,
  pickProductionVersionCode,
  runStoreUpdateCheck,
  type CheckDeps,
  type Platform,
  type StoreVersions,
} from "../../src/triggers/app_update/check_store_updates";

function deps(state: StoreVersions, live: { ios?: string | Error; android?: number | Error }) {
  const written: StoreVersions[] = [];
  const notified: Platform[] = [];
  const pick = <T>(v: T | Error | undefined) => async () => {
    if (v instanceof Error) throw v;
    return v;
  };
  const d: CheckDeps = {
    fetchIos: pick(live.ios) as CheckDeps["fetchIos"],
    fetchAndroid: pick(live.android) as CheckDeps["fetchAndroid"],
    readState: async () => state,
    writeState: async (patch) => void written.push(patch),
    notify: async (p) => void notified.push(p),
  };
  return { d, written, notified };
}

describe("isNewerVersion", () => {
  it("compares numerically", () => {
    expect(isNewerVersion("1.0.10", "1.0.2")).toBe(true);
    expect(isNewerVersion("1.1", "1.0.9")).toBe(true);
    expect(isNewerVersion("1.0.2", "1.0.2")).toBe(false);
    expect(isNewerVersion("1.0", "1.0.0")).toBe(false);
    expect(isNewerVersion("1.0.1", "1.0.2")).toBe(false);
    expect(isNewerVersion("abc", "1.0.2")).toBe(false);
  });
});

describe("parsers", () => {
  it("reads the Apple version", () => {
    expect(parseAppleVersion({ resultCount: 1, results: [{ version: "1.0.2" }] })).toBe("1.0.2");
    expect(parseAppleVersion({ resultCount: 0, results: [] })).toBeUndefined();
    expect(parseAppleVersion(null)).toBeUndefined();
  });

  it("takes the highest completed Play version code and ignores a staged rollout", () => {
    expect(
      pickProductionVersionCode({
        releases: [
          { status: "completed", versionCodes: ["10", "12"] },
          { status: "inProgress", versionCodes: ["14"] },
          { status: "draft", versionCodes: ["15"] },
        ],
      }),
    ).toBe(12);
    expect(pickProductionVersionCode({ releases: [] })).toBeUndefined();
    expect(pickProductionVersionCode({})).toBeUndefined();
  });
});

describe("runStoreUpdateCheck", () => {
  it("first run only records the state, never notifies", async () => {
    const { d, written, notified } = deps({}, { ios: "1.0.2", android: 12 });
    expect(await runStoreUpdateCheck(d)).toEqual([]);
    expect(notified).toEqual([]);
    expect(written).toEqual([{ ios: "1.0.2" }, { android: 12 }]);
  });

  it("notifies a newer version, once, on its own platform", async () => {
    const { d, written, notified } = deps({ ios: "1.0.1", android: 12 }, { ios: "1.0.2", android: 12 });
    expect(await runStoreUpdateCheck(d)).toEqual(["ios"]);
    expect(notified).toEqual(["ios"]);
    expect(written).toEqual([{ ios: "1.0.2" }]);
  });

  it("notifies Android on a higher version code", async () => {
    const { d, notified } = deps({ ios: "1.0.2", android: 12 }, { ios: "1.0.2", android: 13 });
    expect(await runStoreUpdateCheck(d)).toEqual(["android"]);
    expect(notified).toEqual(["android"]);
  });

  it("does nothing when nothing changed", async () => {
    const { d, written, notified } = deps({ ios: "1.0.2", android: 12 }, { ios: "1.0.2", android: 12 });
    expect(await runStoreUpdateCheck(d)).toEqual([]);
    expect(notified).toEqual([]);
    expect(written).toEqual([]);
  });

  it("ignores an older iOS version served by a stale Apple cache", async () => {
    const { d, written, notified } = deps({ ios: "1.0.3", android: 12 }, { ios: "1.0.2", android: 12 });
    await runStoreUpdateCheck(d);
    expect(notified).toEqual([]);
    expect(written).toEqual([]);
  });

  it("an unreadable store is skipped without blocking the other", async () => {
    const { d, notified } = deps({ ios: "1.0.1", android: 12 }, { ios: new Error("apple down"), android: 13 });
    expect(await runStoreUpdateCheck(d)).toEqual(["android"]);
    expect(notified).toEqual(["android"]);
  });

  it("a failed send keeps the state unchanged so the next run retries", async () => {
    const { d, written } = deps({ ios: "1.0.1" }, { ios: "1.0.2" });
    d.notify = async () => {
      throw new Error("fcm down");
    };
    await runStoreUpdateCheck(d);
    expect(written).toEqual([]);
  });
});
