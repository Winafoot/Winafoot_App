"use client";
import { useEffect, useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import type { ColumnDef } from "@tanstack/react-table";
import { Trash2, UserPlus } from "lucide-react";
import Link from "next/link";
import { BulkDeleteDialog } from "@/components/bulk-delete-dialog";
import { DataTable } from "@/components/data-table";
import { PageHeader } from "@/components/page-header";
import { Alert } from "@/components/ui/alert";
import { CoachStatusBadge, SubscriptionBadge } from "@/components/coach-badges";
import { Button } from "@/components/ui/button";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { listLastSignIns } from "@/lib/callables";
import { useCoaches, type Coach } from "@/lib/data";
import { TEAM_CATEGORIES, TEAM_FORMATS } from "@/lib/team-options";
import { coachPhone, formatDate, formatDateTime, formatPhone, toDate } from "@/lib/utils";

type StatusFilter = "all" | "active" | "disabled" | "incomplete";

const PROVIDER_LABELS: Record<string, string> = { password: "E-mail", "google.com": "Google", "apple.com": "Apple" };
const providerLabel = (ids?: string[]) => (ids ?? []).map((id) => PROVIDER_LABELS[id] ?? id).join(", ");

export default function CoachesPage() {
  const router = useRouter();
  const { data, loading, error } = useCoaches();
  const [status, setStatus] = useState<StatusFilter>("all");
  // Dernière connexion (Firebase Auth) : chargée à part ; la colonne reste vide tant qu'elle n'est pas arrivée ou en cas d'échec.
  const [lastSignIns, setLastSignIns] = useState<Record<string, string | null> | null>(null);
  const [providers, setProviders] = useState<Record<string, string[]> | null>(null);
  const [lastSignInsFailed, setLastSignInsFailed] = useState(false);
  useEffect(() => {
    let cancelled = false;
    listLastSignIns({})
      .then((r) => {
        if (cancelled) return;
        setLastSignIns(r.lastSignIns);
        setProviders(r.providers ?? {});
      })
      .catch((e) => {
        console.error("listLastSignIns", e);
        if (!cancelled) setLastSignInsFailed(true);
      });
    return () => {
      cancelled = true;
    };
  }, []);
  const [selected, setSelected] = useState<Coach[]>([]);
  const [deleting, setDeleting] = useState(false);
  // Changer la clé remonte le tableau : la sélection repart de zéro (changement de filtre, fin d'une suppression).
  const [tableKey, setTableKey] = useState(0);
  const resetSelection = () => {
    setSelected([]);
    setTableKey((k) => k + 1);
  };

  const rows = useMemo(
    () =>
      data.filter((c) => {
        if (status === "disabled") return c.disabled === true;
        if (status === "incomplete") return c.profilCompleted === false && !c.disabled;
        if (status === "active") return !c.disabled && c.profilCompleted !== false;
        return true;
      }),
    [data, status],
  );

  const columns = useMemo<ColumnDef<Coach, unknown>[]>(
    () => [
      {
        id: "name",
        header: "Coach",
        accessorFn: (c) => {
          const phone = coachPhone(c)?.number;
          // Le numéro est cherchable tel que stocké (+33612345678) comme affiché (06 12 34 56 78).
          return `${c.coachName ?? c.firstname ?? ""} ${c.email ?? ""} ${phone ?? ""} ${phone ? formatPhone(phone) : ""}`.trim();
        },
        cell: ({ row }) => {
          const phone = coachPhone(row.original);
          return (
            <div className="max-w-40 @2xl:max-w-56">
              <p className="truncate font-medium">{row.original.coachName ?? row.original.firstname ?? "—"}</p>
              <p className="truncate text-xs text-muted-foreground">{row.original.email}</p>
              {phone && (
                <p className="truncate text-xs text-muted-foreground">
                  {formatPhone(phone.number)}
                  {!phone.verified && " · non vérifié"}
                </p>
              )}
            </div>
          );
        },
      },
      {
        id: "team",
        header: "Équipe",
        meta: { className: "hidden @lg:table-cell" },
        accessorFn: (c) => `${c.teamName ?? ""} ${TEAM_CATEGORIES[c.category ?? ""] ?? c.category ?? ""}`.trim(),
        cell: ({ row }) => {
          const { teamName, category, teamFormat } = row.original;
          const details = [TEAM_CATEGORIES[category ?? ""] ?? category, teamFormat ? `Foot à ${teamFormat}` : null].filter(Boolean);
          return (
            <div className="max-w-44">
              <p className="truncate">{teamName ?? "—"}</p>
              {details.length > 0 && <p className="truncate text-xs text-muted-foreground">{details.join(" · ")}</p>}
            </div>
          );
        },
      },
      {
        id: "provider",
        header: "Inscription",
        meta: { className: "hidden @2xl:table-cell" },
        accessorFn: (c) => providerLabel(providers?.[c.id]),
        cell: ({ getValue }) => (providers == null ? (lastSignInsFailed ? "—" : "…") : (getValue() as string) || "—"),
      },
      { id: "status", header: "Statut", enableSorting: false, accessorFn: () => "", cell: ({ row }) => <CoachStatusBadge coach={row.original} /> },
      {
        id: "subscription",
        header: "Abonnement",
        accessorFn: (c) => c.subscription?.status ?? "",
        cell: ({ row }) => <SubscriptionBadge coach={row.original} />,
      },
      {
        id: "createdAt",
        header: "Créé le",
        meta: { className: "hidden whitespace-nowrap @3xl:table-cell" },
        accessorFn: (c) => toDate(c.createdAt)?.getTime() ?? 0,
        cell: ({ row }) => formatDate(row.original.createdAt),
      },
      {
        id: "lastSignIn",
        header: "Dernière connexion",
        meta: { className: "hidden @4xl:table-cell" },
        accessorFn: (c) => toDate(lastSignIns?.[c.id])?.getTime() ?? 0,
        cell: ({ row }) => {
          if (lastSignIns == null) return lastSignInsFailed ? "—" : "…";
          const at = lastSignIns[row.original.id];
          return at ? formatDateTime(at) : "Jamais";
        },
      },
    ],
    [lastSignIns, lastSignInsFailed, providers],
  );

  return (
    <>
      <PageHeader
        title="Coachs"
        description="Comptes coach de l'application. Cliquez sur une ligne pour ouvrir la fiche."
        actions={
          <Button asChild>
            <Link href="/creer-coach/">
              <UserPlus /> Créer un coach
            </Link>
          </Button>
        }
      />
      {error && <Alert variant="destructive" className="mb-4">Lecture impossible : {error.message}</Alert>}
      <DataTable
        key={tableKey}
        selectable
        getRowId={(c) => c.id}
        onSelectionChange={setSelected}
        columns={columns}
        data={rows}
        loading={loading}
        searchPlaceholder="Rechercher un coach, une équipe…"
        emptyMessage="Aucun coach ne correspond."
        initialSorting={[{ id: "createdAt", desc: true }]}
        onRowClick={(c) => router.push(`/coachs/detail/?uid=${encodeURIComponent(c.id)}`)}
        toolbar={
          <>
          <Select
            value={status}
            onValueChange={(v) => {
              setStatus(v as StatusFilter);
              resetSelection();
            }}
          >
            <SelectTrigger className="w-44" aria-label="Filtrer par statut">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Tous les statuts</SelectItem>
              <SelectItem value="active">Actifs</SelectItem>
              <SelectItem value="incomplete">Profil incomplet</SelectItem>
              <SelectItem value="disabled">Désactivés</SelectItem>
            </SelectContent>
          </Select>
          {selected.length > 0 && (
            <Button variant="destructive" onClick={() => setDeleting(true)}>
              <Trash2 /> Supprimer la sélection ({selected.length})
            </Button>
          )}
          </>
        }
      />
      <BulkDeleteDialog
        open={deleting}
        coaches={selected}
        onClose={() => setDeleting(false)}
        onFinished={resetSelection}
      />
      <p className="mt-3 text-xs text-muted-foreground">
        Formats : {TEAM_FORMATS.map((f) => f.label.split(" — ")[0]).join(", ")}.
      </p>
    </>
  );
}
