import {
  executeMockAuthAction,
  executeMockQuery,
  executeMockRpc,
  getMockState,
  type QueryPayload,
} from "./mock-store";

export async function handleMockSupabaseRequest(
  request: Request,
  splat?: string,
): Promise<Response | null> {
  if (process.env["SUPABASE_URL"] && process.env["SUPABASE_PUBLISHABLE_KEY"]) {
    return null;
  }
  let subPath = splat;
  if (subPath === undefined) {
    const url = new URL(request.url, "http://localhost");
    if (!url.pathname.startsWith("/api/mock-supabase/")) {
      return null;
    }
    subPath = url.pathname.slice("/api/mock-supabase/".length);
  }
  subPath = subPath.replace(/^\/+/, "");
  if (subPath === "query" && request.method === "POST") {
    const payload = (await request.json()) as QueryPayload;
    return Response.json(executeMockQuery(payload));
  }
  if (subPath === "rpc" && request.method === "POST") {
    const { fn, args } = (await request.json()) as {
      fn: string;
      args?: Record<string, unknown>;
    };
    return Response.json(executeMockRpc(fn, args));
  }
  if (subPath === "auth" && request.method === "POST") {
    const { action, payload } = (await request.json()) as {
      action: string;
      payload?: Record<string, unknown>;
    };
    return Response.json(executeMockAuthAction(action, payload));
  }
  if (subPath.startsWith("storage/")) {
    const rest = subPath.slice("storage/".length);
    const slashIdx = rest.indexOf("/");
    if (slashIdx === -1) return new Response("Not found", { status: 404 });
    const bucket = decodeURIComponent(rest.slice(0, slashIdx));
    const tail = rest.slice(slashIdx + 1);
    if (tail === "upload" && request.method === "POST") {
      const storagePath = request.headers.get("x-storage-path");
      if (!storagePath) return new Response("Missing path", { status: 400 });
      const contentType = request.headers.get("content-type") || "application/octet-stream";
      const data = new Uint8Array(await request.arrayBuffer());
      getMockState().storage.set(`${bucket}/${storagePath}`, { data, contentType });
      return Response.json({ path: storagePath });
    }
    if (request.method === "GET") {
      const item = getMockState().storage.get(`${bucket}/${tail}`);
      if (!item) return new Response("Not found", { status: 404 });
      return new Response(new Blob([Uint8Array.from(item.data)], { type: item.contentType }), {
        headers: { "content-type": item.contentType },
      });
    }
  }
  return new Response("Not found", { status: 404 });
}
