import { describe, expect, it, vi } from "vitest";

vi.mock("firebase-functions/logger", () => ({ debug: vi.fn(), error: vi.fn(), info: vi.fn(), log: vi.fn(), warn: vi.fn() }));

import { buildAnnouncement } from "../../src/triggers/app_update/check_store_updates";
import { syncTopicSubscriptions, type MetadataEntry, type SyncDeps } from "../../src/triggers/app_update/sync_topic_subscriptions";

function setup(entries: MetadataEntry[], failing: string[] = []) {
  const subscribed: string[][] = [];
  const unsubscribed: string[][] = [];
  const marked: Array<{ path: string; token: string }> = [];
  const cleared: string[] = [];
  const deps: SyncDeps = {
    listEntries: async () => entries,
    subscribe: async (tokens) => {
      subscribed.push(tokens);
      return new Set(tokens.filter((t) => !failing.includes(t)));
    },
    unsubscribe: async (tokens) => {
      unsubscribed.push(tokens);
      return new Set(tokens.filter((t) => !failing.includes(t)));
    },
    markSynced: async (done) => void marked.push(...done),
    clearSynced: async (paths) => void cleared.push(...paths),
  };
  return { deps, subscribed, unsubscribed, marked, cleared };
}

describe("syncTopicSubscriptions", () => {
  it("subscribes new tokens and remembers them", async () => {
    const { deps, subscribed, marked } = setup([
      { path: "users/a/metadata/metadata", token: "ta" },
      { path: "users/b/metadata/metadata", token: "tb" },
    ]);
    const report = await syncTopicSubscriptions(deps);
    expect(subscribed).toEqual([["ta", "tb"]]);
    expect(marked.map((m) => m.token)).toEqual(["ta", "tb"]);
    expect(report.subscribed).toBe(2);
  });

  it("skips tokens already synced and renews a changed token", async () => {
    const { deps, subscribed } = setup([
      { path: "users/a/metadata/metadata", token: "ta", syncedToken: "ta" },
      { path: "users/b/metadata/metadata", token: "tb2", syncedToken: "tb1" },
    ]);
    const report = await syncTopicSubscriptions(deps);
    expect(subscribed).toEqual([["tb2"]]);
    expect(report.alreadySynced).toBe(1);
  });

  it("does not remember a failed subscription, so it is retried next pass", async () => {
    const { deps, marked } = setup(
      [
        { path: "users/a/metadata/metadata", token: "ta" },
        { path: "users/b/metadata/metadata", token: "tb" },
      ],
      ["tb"],
    );
    const report = await syncTopicSubscriptions(deps);
    expect(marked.map((m) => m.token)).toEqual(["ta"]);
    expect(report.failed).toBe(1);
  });

  it("unsubscribes the remembered token when notifications were turned off", async () => {
    const { deps, subscribed, unsubscribed, cleared } = setup([{ path: "users/a/metadata/metadata", token: "", syncedToken: "old" }]);
    const report = await syncTopicSubscriptions(deps);
    expect(subscribed).toEqual([]);
    expect(unsubscribed).toEqual([["old"]]);
    expect(cleared).toEqual(["users/a/metadata/metadata"]);
    expect(report.unsubscribed).toBe(1);
  });

  it("keeps the remembered token when the unsubscription failed", async () => {
    const { deps, cleared } = setup([{ path: "users/a/metadata/metadata", token: "", syncedToken: "old" }], ["old"]);
    await syncTopicSubscriptions(deps);
    expect(cleared).toEqual([]);
  });
});

describe("buildAnnouncement", () => {
  it("iOS: platform topic or common topic, visible content only in the apns block", () => {
    const m: any = buildAnnouncement("ios");
    expect(m.condition).toBe("'app_updates_ios' in topics || 'app_updates_all' in topics");
    expect(m.apns.payload.aps.alert.title).toBe("Wina");
    expect(m.apns.payload.route).toBe("app_update");
    expect(m.notification).toBeUndefined();
    expect(m.data).toBeUndefined();
    expect(m.android).toBeUndefined();
  });

  it("Android: platform topic or common topic, visible content only in the android block", () => {
    const m: any = buildAnnouncement("android");
    expect(m.condition).toBe("'app_updates_android' in topics || 'app_updates_all' in topics");
    expect(m.android.notification.title).toBe("Wina");
    expect(m.android.data.route).toBe("app_update");
    expect(m.notification).toBeUndefined();
    expect(m.data).toBeUndefined();
    expect(m.apns).toBeUndefined();
  });
});
