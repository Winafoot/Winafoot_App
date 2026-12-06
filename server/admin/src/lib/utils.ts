import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export const cn = (...inputs: ClassValue[]) => twMerge(clsx(inputs));

const dateTime = new Intl.DateTimeFormat("fr-FR", { dateStyle: "short", timeStyle: "short" });
const dateOnly = new Intl.DateTimeFormat("fr-FR", { dateStyle: "medium" });

/** Accepte un Timestamp Firestore, une Date ou une chaîne ISO ; « — » si la valeur est absente ou invalide. */
export function toDate(value: unknown): Date | null {
  if (value == null) return null;
  if (value instanceof Date) return value;
  if (typeof value === "object" && "toDate" in (value as object)) return (value as { toDate: () => Date }).toDate();
  if (typeof value === "string" || typeof value === "number") {
    const d = new Date(value);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  return null;
}
export const formatDateTime = (value: unknown) => {
  const d = toDate(value);
  return d ? dateTime.format(d) : "—";
};
export const formatDate = (value: unknown) => {
  const d = toDate(value);
  return d ? dateOnly.format(d) : "—";
};
export const formatNumber = (n: number) => new Intl.NumberFormat("fr-FR").format(n);

/** `+33612345678` → `06 12 34 56 78` ; tout autre texte est renvoyé tel quel. */
export function formatPhone(phone: string): string {
  const m = /^\+33([1-9]\d{8})$/.exec(phone);
  return m ? `0${m[1]}`.replace(/(\d{2})(?=\d)/g, "$1 ") : phone;
}

/**
 * Numéro à afficher pour un coach : celui vérifié par SMS (`verifiedPhone`, écrit par le serveur seul) s'il existe,
 * sinon celui saisi (`phone`, modifiable par le coach : non prouvé). `null` si aucun.
 */
export function coachPhone(c: { phone?: string | null; verifiedPhone?: string | null }): { number: string; verified: boolean } | null {
  const verified = c.verifiedPhone?.trim();
  if (verified) return { number: verified, verified: true };
  const typed = c.phone?.trim();
  return typed ? { number: typed, verified: false } : null;
}
