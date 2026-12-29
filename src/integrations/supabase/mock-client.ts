import type { Database } from "./types";
import {
  createMockAuthUser,
  deleteMockAuthUser,
  executeMockAuthAction,
  executeMockQuery,
  executeMockRpc,
  getMockState,
  verifyMockToken,
  type QueryFilter,
  type QueryOrder,
  type QueryPayload,
  type QueryResponse,
} from "./mock-store";

type TableName = keyof Database["public"]["Tables"];

interface MockSession {
  access_token: string;
  token_type: string;
  user: { id: string; email: string; created_at: string };
}

type AuthListener = (event: string, session: MockSession | null) => void;

const STORAGE_KEY = "claumaq.mock.session";
const authListeners = new Set<AuthListener>();

function isBrowser(): boolean {
  return typeof window !== "undefined";
}

function readStoredSession(): MockSession | null {
  if (!isBrowser()) return null;
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    return JSON.parse(raw) as MockSession;
  } catch {
    return null;
  }
}

function writeStoredSession(session: MockSession | null) {
  if (!isBrowser()) return;
  try {
    if (session) window.localStorage.setItem(STORAGE_KEY, JSON.stringify(session));
    else window.localStorage.removeItem(STORAGE_KEY);
  } catch {
    // ignore blocked storage
  }
}

function notifyAuthListeners(event: string, session: MockSession | null) {
  for (const listener of authListeners) {
    try {
      listener(event, session);
    } catch {
      // ignore listener error
    }
  }
}

async function runQuery(payload: QueryPayload): Promise<QueryResponse> {
  if (!isBrowser()) {
    return executeMockQuery(payload);
  }
  try {
    const res = await fetch("/api/mock-supabase/query", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return (await res.json()) as QueryResponse;
  } catch {
    return executeMockQuery(payload);
  }
}

async function runRpc(fn: string, args?: Record<string, unknown>): Promise<QueryResponse<boolean>> {
  if (!isBrowser()) {
    return executeMockRpc(fn, args);
  }
  try {
    const res = await fetch("/api/mock-supabase/rpc", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ fn, args }),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return (await res.json()) as QueryResponse<boolean>;
  } catch {
    return executeMockRpc(fn, args);
  }
}

async function runAuth(action: string, payload: Record<string, unknown> = {}) {
  if (!isBrowser()) {
    return executeMockAuthAction(action, payload);
  }
  try {
    const res = await fetch("/api/mock-supabase/auth", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ action, payload }),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return (await res.json()) as ReturnType<typeof executeMockAuthAction>;
  } catch {
    return executeMockAuthAction(action, payload);
  }
}

class MockQueryBuilder implements PromiseLike<QueryResponse> {
  private payload: QueryPayload;

  constructor(table: TableName) {
    this.payload = {
      table,
      operation: "select",
      columns: "*",
      filters: [],
      orderBy: [],
      singleMode: null,
      countMode: null,
      head: false,
      returning: false,
    };
  }

  select(columns = "*", options?: { count?: "exact"; head?: boolean }): this {
    if (
      this.payload.operation === "insert" ||
      this.payload.operation === "update" ||
      this.payload.operation === "delete"
    ) {
      this.payload.returning = true;
    } else {
      this.payload.operation = "select";
    }
    this.payload.columns = columns;
    if (options?.count) this.payload.countMode = options.count;
    if (options?.head !== undefined) this.payload.head = options.head;
    return this;
  }

  insert(values: unknown): this {
    this.payload.operation = "insert";
    this.payload.values = values;
    return this;
  }

  update(values: unknown): this {
    this.payload.operation = "update";
    this.payload.values = values;
    return this;
  }

  delete(): this {
    this.payload.operation = "delete";
    return this;
  }

  eq(column: string, value: unknown): this {
    const filters: QueryFilter[] = this.payload.filters ?? [];
    filters.push({ column, value });
    this.payload.filters = filters;
    return this;
  }

  order(column: string, options?: { ascending?: boolean }): this {
    const orderBy: QueryOrder[] = this.payload.orderBy ?? [];
    orderBy.push({ column, ascending: options?.ascending ?? true });
    this.payload.orderBy = orderBy;
    return this;
  }

  limit(count: number): this {
    this.payload.limitCount = count;
    return this;
  }

  single(): this {
    this.payload.singleMode = "single";
    this.payload.returning = true;
    return this;
  }

  maybeSingle(): this {
    this.payload.singleMode = "maybeSingle";
    this.payload.returning = true;
    return this;
  }

  then<TResult1 = QueryResponse, TResult2 = never>(
    onfulfilled?: ((value: QueryResponse) => TResult1 | PromiseLike<TResult1>) | null,
    onrejected?: ((reason: unknown) => TResult2 | PromiseLike<TResult2>) | null,
  ): Promise<TResult1 | TResult2> {
    return runQuery(this.payload).then(onfulfilled, onrejected);
  }
}

export function createMockSupabaseClient(fixedToken?: string) {
  return {
    from(table: TableName) {
      return new MockQueryBuilder(table);
    },
    rpc(fn: string, args?: Record<string, unknown>) {
      return runRpc(fn, args);
    },
    auth: {
      async getSession() {
        const session = readStoredSession();
        return { data: { session }, error: null };
      },
      async getUser(jwt?: string) {
        const token = jwt ?? fixedToken ?? readStoredSession()?.access_token ?? "";
        if (!token) return { data: { user: null }, error: null };
        const res = await runAuth("getUser", { token });
        if (!res.data?.user && !fixedToken && isBrowser()) {
          writeStoredSession(null);
        }
        return res;
      },
      async getClaims(jwt?: string) {
        const token = jwt ?? fixedToken ?? readStoredSession()?.access_token ?? "";
        const claims = token ? verifyMockToken(token) : null;
        if (!claims) return { data: null, error: { message: "Invalid token" } };
        return { data: { claims }, error: null };
      },
      async signInWithPassword(credentials: { email: string; password: string }) {
        const res = await runAuth("signInWithPassword", credentials);
        if (!res.error && res.data && "session" in res.data && res.data.session) {
          const session = res.data.session as MockSession;
          writeStoredSession(session);
          notifyAuthListeners("SIGNED_IN", session);
        }
        return res;
      },
      async signOut() {
        writeStoredSession(null);
        notifyAuthListeners("SIGNED_OUT", null);
        return { error: null };
      },
      async resetPasswordForEmail(email: string, options?: { redirectTo?: string }) {
        return runAuth("resetPasswordForEmail", { email, redirectTo: options?.redirectTo });
      },
      async updateUser(attributes: { password?: string }) {
        const token = fixedToken ?? readStoredSession()?.access_token ?? "";
        const res = await runAuth("updateUser", { token, ...attributes });
        if (!res.error) {
          notifyAuthListeners("USER_UPDATED", readStoredSession());
        }
        return res;
      },
      onAuthStateChange(callback: AuthListener) {
        authListeners.add(callback);
        return {
          data: {
            subscription: {
              unsubscribe: () => {
                authListeners.delete(callback);
              },
            },
          },
        };
      },
      admin: {
        async createUser(params: {
          email: string;
          password: string;
          email_confirm?: boolean;
          user_metadata?: { full_name?: string };
        }) {
          return createMockAuthUser(params);
        },
        async deleteUser(userId: string) {
          return deleteMockAuthUser(userId);
        },
      },
    },
    storage: {
      from(bucket: string) {
        return {
          async upload(path: string, file: File | Blob, options?: { contentType?: string }) {
            const contentType = options?.contentType || file.type || "application/octet-stream";
            if (!isBrowser()) {
              const buf = new Uint8Array(await file.arrayBuffer());
              getMockState().storage.set(`${bucket}/${path}`, { data: buf, contentType });
              return { data: { path }, error: null };
            }
            const res = await fetch(
              `/api/mock-supabase/storage/${encodeURIComponent(bucket)}/upload`,
              {
                method: "POST",
                headers: {
                  "content-type": contentType,
                  "x-storage-path": path,
                },
                body: file,
              },
            );
            if (!res.ok) {
              return { data: null, error: { message: "Upload failed" } };
            }
            return { data: { path }, error: null };
          },
          async createSignedUrl(path: string, _expiresIn: number) {
            return {
              data: {
                signedUrl: `/api/mock-supabase/storage/${encodeURIComponent(bucket)}/${path}`,
              },
              error: null,
            };
          },
        };
      },
    },
  };
}
