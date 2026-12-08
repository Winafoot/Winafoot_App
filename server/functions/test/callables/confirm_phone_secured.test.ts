import { describe, expect, it } from "vitest";
import { auth, firestore } from "firebase-admin";
import confirmPhone, { ALLOWED_E164 } from "../../src/callables/auth/confirm_phone_secured";

function caller(uid: string) {
  return { uid, token: {} };
}

const userDoc = (uid: string) => firestore().collection("users").doc(uid);

describe("ALLOWED_E164", () => {
  it("accepts a French mobile or landline in international form", () => {
    expect(ALLOWED_E164.test("+33612345678")).toBe(true);
    expect(ALLOWED_E164.test("+33145678901")).toBe(true);
  });

  it("rejects other countries and malformed numbers", () => {
    expect(ALLOWED_E164.test("+32470123456")).toBe(false);
    expect(ALLOWED_E164.test("0612345678")).toBe(false);
    expect(ALLOWED_E164.test("+330612345678")).toBe(false);
    expect(ALLOWED_E164.test("+3361234567")).toBe(false);
  });
});

describe("ALLOWED_E164 en Afrique francophone", () => {
  it("accepts the open countries, keeping the leading zero where it is part of the number", () => {
    for (const phone of ["+242066123456", "+2250707123456", "+2290190011234", "+24106031234", "+221771234567"]) {
      expect(ALLOWED_E164.test(phone), phone).toBe(true);
    }
  });
});

describe("confirmPhone (secured)", () => {
  it("copies the verified phone from the Auth account into the profile", async () => {
    const { uid } = await auth().createUser({ email: "tel@club.test", phoneNumber: "+33612345678" });
    await userDoc(uid).set({ id: uid });

    expect(await confirmPhone({}, caller(uid))).toEqual({ phone: "+33612345678" });

    const user = await userDoc(uid).get();
    expect(user.get("phone")).toBe("+33612345678");
    expect(user.get("verifiedPhone")).toBe("+33612345678");
    expect(user.get("id")).toBe(uid);
  });

  it("ignores any phone sent by the client", async () => {
    const { uid } = await auth().createUser({ email: "tel2@club.test", phoneNumber: "+33698765432" });

    await confirmPhone({ phone: "+33600000000" }, caller(uid));

    const user = await userDoc(uid).get();
    expect(user.get("phone")).toBe("+33698765432");
    expect(user.get("verifiedPhone")).toBe("+33698765432");
  });

  it("is idempotent", async () => {
    const { uid } = await auth().createUser({ email: "tel3@club.test", phoneNumber: "+33611223344" });
    await confirmPhone({}, caller(uid));
    await expect(confirmPhone({}, caller(uid))).resolves.toEqual({ phone: "+33611223344" });
  });

  it("refuses an account without a verified phone", async () => {
    const { uid } = await auth().createUser({ email: "sans@club.test" });

    await expect(confirmPhone({}, caller(uid))).rejects.toMatchObject({ code: "failed-precondition" });
    expect((await userDoc(uid).get()).exists).toBe(false);
  });

  it("refuses a phone from a country that is not open", async () => {
    const { uid } = await auth().createUser({ email: "be@club.test", phoneNumber: "+32470123456" });

    await expect(confirmPhone({}, caller(uid))).rejects.toMatchObject({ code: "failed-precondition" });
  });
});
