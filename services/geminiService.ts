import { supabase } from "./supabaseClient";

async function requestAnalysis<T>(kind: "rent_default" | "maintenance_summary", text: string): Promise<T> {
  const { data, error } = await supabase.functions.invoke("gemini-analysis", {
    body: { kind, text },
  });
  if (error) throw new Error("AI analysis is unavailable");
  return data as T;
}

export const predictRentDefault = (tenantHistory: string) =>
  requestAnalysis<{ riskScore: number; summary: string; recommendation: string }>("rent_default", tenantHistory);

export const summarizeMaintenanceRequest = (description: string) =>
  requestAnalysis<{ category: string; priority: string; summary: string }>("maintenance_summary", description);
