import { useMemo } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link, useParams } from "react-router-dom";
import type { AlignedData } from "uplot";
import { backend, MachineError, type Shot, type ShotSample } from "../lib/api";
import { finalCupWeight } from "../lib/cupWeight";
import { Card, ErrorBox, PageHeader, Spinner } from "../components/ui";
import ShotChart from "../components/ShotChart";
import ShotAnalysisPanel from "../components/ShotAnalysisPanel";
import ShotCoachPanel from "../components/ShotCoachPanel";
import ShotComparePanel from "../components/ShotComparePanel";
import ShotFeedbackCard from "../components/ShotFeedbackCard";

export default function ShotDetailPage() {
  const { id = "" } = useParams();
  const { data, isLoading, error } = useQuery({
    queryKey: ["shot", id],
    queryFn: () => backend.getShot(id),
    enabled: !!id,
  });

  // Ghost: best sibling shot on the same profile (highest rating, else most
  // recent), excluding this one. Uses the existing list + shot endpoints.
  const siblings = useQuery({
    queryKey: ["shots", "ghost-candidates"],
    queryFn: () => backend.listShots(200),
    enabled: !!data?.profile_id,
  });
  const ghostId = useMemo(() => {
    if (!data?.profile_id || !siblings.data) return null;
    const c = siblings.data.filter((s) => s.profile_id === data.profile_id && s.id !== data.id);
    c.sort((a, b) => (b.rating ?? 0) - (a.rating ?? 0) || b.time - a.time);
    return c[0]?.id ?? null;
  }, [data, siblings.data]);
  const ghost = useQuery({
    queryKey: ["shot", ghostId],
    queryFn: () => backend.getShot(ghostId!),
    enabled: !!ghostId,
  });

  const chart = useMemo(
    () => (data ? buildChart(data.samples, ghost.data?.samples) : null),
    [data, ghost.data],
  );

  return (
    <div className="space-y-6">
      <PageHeader
        title={data?.name || "Shot"}
        subtitle={data ? formatHeader(data) : id}
        actions={
          <Link
            to="/history"
            className="rounded-md border border-neutral-700 bg-neutral-900 px-3 py-1.5 text-sm hover:bg-neutral-800"
          >
            Back
          </Link>
        }
      />

      {isLoading && <Spinner />}
      {error && (
        <ErrorBox
          title="Could not load shot"
          detail={
            error instanceof MachineError
              ? `${error.status}: ${JSON.stringify(error.body)}`
              : String(error)
          }
        />
      )}

      {data && chart && (
        <>
          <Card title="Pressure · flow · weight">
            <ShotChart
              data={chart.data}
              series={chart.series}
              scales={chart.scales}
              height={320}
              zoomable
            />
          </Card>
          <Card title="Summary">
            <dl className="grid gap-2 text-sm md:grid-cols-3">
              <KV k="Samples" v={String(data.sample_count)} />
              <KV k="Duration (s)" v={chart.durationS.toFixed(1)} />
              <KV k="Peak pressure (bar)" v={chart.peak.pressure.toFixed(2)} />
              <KV k="Peak flow (ml/s)" v={chart.peak.flow.toFixed(2)} />
              <KV k="Final weight (g)" v={chart.peak.weight.toFixed(2)} />
              <KV k="Profile" v={data.profile_name || "(none)"} />
            </dl>
          </Card>
          <ShotFeedbackCard
            shotId={data.id}
            initialRating={data.rating ?? null}
            initialNote={data.note ?? ""}
            initialBeanId={data.bean_id ?? ""}
            initialGrind={data.grind ?? ""}
            initialGrindRPM={data.grind_rpm ?? null}
          />
          <ShotAnalysisPanel shotId={data.id} profileId={data.profile_id} />
          <ShotCoachPanel shotId={data.id} profileId={data.profile_id} />
          <ShotComparePanel shotId={data.id} profileId={data.profile_id} />
        </>
      )}
    </div>
  );
}

function KV({ k, v }: { k: string; v: string }) {
  return (
    <div className="flex items-baseline justify-between gap-3 border-b border-neutral-900/70 pb-1">
      <dt className="text-neutral-500">{k}</dt>
      <dd className="font-mono text-neutral-200">{v}</dd>
    </div>
  );
}

function formatHeader(s: Shot): string {
  const when = s.time ? new Date(s.time * 1000).toLocaleString() : "";
  const parts = [when, s.profile_name].filter(Boolean);
  return parts.join(" · ");
}

// Seconds-from-start axis, same rule as the main chart.
function sampleXs(samples: ShotSample[]): number[] {
  const t0p = samples.length ? numOrNaN(samples[0].profile_time) : NaN;
  const t0t = samples.length ? numOrNaN(samples[0].time) : NaN;
  return samples.map((s, i) =>
    !Number.isNaN(t0p)
      ? (numOrNaN(s.profile_time) - t0p) / 1000
      : !Number.isNaN(t0t)
        ? (numOrNaN(s.time) - t0t) / 1000
        : i,
  );
}

// Linear resample of (gx, gy) onto xs; null (uPlot gap) outside the ghost's range.
function resample(gx: number[], gy: number[], xs: ArrayLike<number>): (number | null)[] {
  const out: (number | null)[] = new Array(xs.length);
  let j = 0;
  for (let i = 0; i < xs.length; i++) {
    const x = xs[i];
    if (!(gx.length > 1) || x < gx[0] || x > gx[gx.length - 1]) {
      out[i] = null;
      continue;
    }
    while (j < gx.length - 2 && gx[j + 1] < x) j++;
    const dx = gx[j + 1] - gx[j];
    const t = dx > 0 ? (x - gx[j]) / dx : 0;
    const v = gy[j] + (gy[j + 1] - gy[j]) * t;
    out[i] = Number.isFinite(v) ? v : null;
  }
  return out;
}

function buildChart(samples: ShotSample[], ghostSamples?: ShotSample[]): {
  data: AlignedData;
  series: {
    label: string;
    stroke: string;
    scale?: string;
    unit?: string;
    dash?: number[];
    fill?: boolean;
    width?: number;
  }[];
  scales: import("uplot").Options["scales"];
  peak: { pressure: number; flow: number; weight: number };
  durationS: number;
} {
  const n = samples.length;
  const x = new Float64Array(n);
  const pressure = new Float64Array(n);
  const flow = new Float64Array(n);
  const gravimetric = new Float64Array(n);
  const weight = new Float64Array(n);

  let peakP = 0;
  let peakF = 0;

  // Time units vary by source:
  //   - live-stream recorder persists `time` in ms and `profile_time` in ms
  //     (since shot start).
  //   - /api/v1/history upserts use the same ms convention.
  // Prefer profile_time (already zero-based) and fall back to `time`
  // normalized to seconds from the first sample. This matches the analyzer
  // and LivePage.
  const t0Profile = n > 0 ? numOrNaN(samples[0].profile_time) : NaN;
  const t0Time = n > 0 ? numOrNaN(samples[0].time) : NaN;
  const useProfile = !Number.isNaN(t0Profile);
  for (let i = 0; i < n; i++) {
    const s = samples[i];
    if (useProfile) {
      x[i] = (numOrNaN(s.profile_time) - t0Profile) / 1000;
    } else if (!Number.isNaN(t0Time)) {
      x[i] = (numOrNaN(s.time) - t0Time) / 1000;
    } else {
      x[i] = i;
    }
    const shot = s.shot ?? {};
    const p = numOrNaN(shot.pressure);
    const f = numOrNaN(shot.flow);
    const g = numOrNaN(shot.gravimetric_flow);
    const w = numOrNaN(shot.weight);
    pressure[i] = p;
    flow[i] = f;
    gravimetric[i] = g;
    weight[i] = w;
    if (!Number.isNaN(p) && p > peakP) peakP = p;
    if (!Number.isNaN(f) && f > peakF) peakF = f;
  }

  // uPlot expects primitive arrays of numbers (NaN permitted for gaps).
  const data: AlignedData = [
    Array.from(x),
    Array.from(pressure),
    Array.from(flow),
    Array.from(gravimetric),
    Array.from(weight),
  ];
  const series: ReturnType<typeof buildChart>["series"] = [
      { label: "pressure", stroke: "#F6A04A", scale: "p", unit: "bar", fill: true, width: 2 },
      { label: "pump flow", stroke: "#5FB0C9", scale: "f", unit: "ml/s" },
      { label: "yield", stroke: "#8FD3E8", scale: "f", unit: "g/s" },
      { label: "weight", stroke: "#7FBA6B", scale: "w", unit: "g" },
  ];
  if (ghostSamples && ghostSamples.length > 1) {
    const gx = sampleXs(ghostSamples);
    const gp = ghostSamples.map((s) => numOrNaN(s.shot?.pressure));
    const gw = ghostSamples.map((s) => numOrNaN(s.shot?.weight));
    data.push(resample(gx, gp, x), resample(gx, gw, x));
    series.push(
      { label: "ghost pressure", stroke: "#F6A04A66", scale: "p", unit: "bar", dash: [6, 4], width: 1.25 },
      { label: "ghost weight", stroke: "#7FBA6B66", scale: "w", unit: "g", dash: [6, 4], width: 1.25 },
    );
  }
  return {
    data,
    series,
    scales: {
      x: { time: false },
      p: { auto: true },
      f: { auto: true },
      w: { auto: true },
    },
    peak: { pressure: peakP, flow: peakF, weight: finalCupWeight(samples) },
    durationS: n > 0 ? x[n - 1] - x[0] : 0,
  };
}

function numOrNaN(v: unknown): number {
  return typeof v === "number" && Number.isFinite(v) ? v : NaN;
}
