import { GoogleGenAI, Type } from "https://esm.sh/@google/genai@1.38.0";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const allowedOrigin = Deno.env.get("APP_ORIGIN") ?? "";
const corsHeaders = {
  "Access-Control-Allow-Origin": allowedOrigin,
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

Deno.serve(async (req) => {
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
    status, headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
  // Disabled by default. This check must precede auth/provider setup so no request
  // can consume Gemini credits until explicitly enabled in server configuration.
  if (Deno.env.get("GEMINI_ANALYSIS_ENABLED") !== "true") {
    return json({ error: "AI analysis is disabled" }, 503);
  }
  if (req.headers.get("Origin") && req.headers.get("Origin") !== allowedOrigin) {
    return json({ error: "Origin not allowed" }, 403);
  }
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authorization = req.headers.get("Authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!authorization?.startsWith("Bearer ") || !supabaseUrl || !anonKey || !apiKey) {
    return json({ error: "Unauthorized or service unavailable" }, 401);
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: { user }, error: authError } = await authClient.auth.getUser();
  if (authError || !user) return json({ error: "Unauthorized" }, 401);

  let payload: { kind?: string; text?: string };
  try { payload = await req.json(); } catch { return json({ error: "Invalid JSON" }, 400); }
  if (!payload.text?.trim() || payload.text.length > 8000 ||
      !["rent_default", "maintenance_summary"].includes(payload.kind ?? "")) {
    return json({ error: "Invalid analysis request" }, 400);
  }

  const ai = new GoogleGenAI({ apiKey });
  const rent = payload.kind === "rent_default";
  const response = await ai.models.generateContent({
    model: "gemini-3-flash-preview",
    contents: rent
      ? `Analyze this tenant payment history. Return risk assessment score (0-100), brief summary, recommendation. History: ${payload.text}`
      : `Categorize and summarize this maintenance request. Suggest priority (Low, Medium, High). Request: ${payload.text}`,
    config: {
      responseMimeType: "application/json",
      responseSchema: rent ? {
        type: Type.OBJECT,
        properties: { riskScore: { type: Type.NUMBER }, summary: { type: Type.STRING }, recommendation: { type: Type.STRING } },
        required: ["riskScore", "summary", "recommendation"],
      } : {
        type: Type.OBJECT,
        properties: { category: { type: Type.STRING }, priority: { type: Type.STRING }, summary: { type: Type.STRING } },
        required: ["category", "priority", "summary"],
      },
    },
  });
  try { return json(JSON.parse(response.text || "{}")); }
  catch { return json({ error: "AI returned an invalid response" }, 502); }
});
