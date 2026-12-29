import { createFileRoute } from "@tanstack/react-router";

export const Route = createFileRoute("/api/mock-supabase/$")({
  server: {
    handlers: {
      GET: async ({ request, params }) => {
        const { handleMockSupabaseRequest } = await import("@/integrations/supabase/mock-http");
        return (
          (await handleMockSupabaseRequest(request, params?._splat || undefined)) ??
          new Response("Not found", { status: 404 })
        );
      },
      POST: async ({ request, params }) => {
        const { handleMockSupabaseRequest } = await import("@/integrations/supabase/mock-http");
        return (
          (await handleMockSupabaseRequest(request, params?._splat || undefined)) ??
          new Response("Not found", { status: 404 })
        );
      },
    },
  },
});
