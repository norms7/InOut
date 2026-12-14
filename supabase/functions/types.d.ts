// Ambient TypeScript declarations for IDE checking of Supabase Edge Functions
// when the Deno VS Code extension is not enabled. Ignored at Deno runtime.

declare namespace Deno {
  export const env: {
    get(key: string): string | undefined;
  };
  export function serve(
    handler: (req: Request) => Response | Promise<Response>,
  ): void;
}

declare module 'https://esm.sh/@supabase/supabase-js@2.45.4' {
  export interface SupabaseError {
    message: string;
  }

  export interface AuthUser {
    id: string;
    email?: string;
  }

  export interface QueryResult<T = unknown> {
    data: T;
    error: SupabaseError | null;
  }

  export interface FilterBuilder<T = unknown> extends PromiseLike<QueryResult<T>> {
    eq(column: string, value: unknown): FilterBuilder<T>;
    order(
      column: string,
      options?: { ascending?: boolean },
    ): FilterBuilder<T>;
    maybeSingle(): Promise<QueryResult<Record<string, unknown> | null>>;
  }

  export interface TableClient {
    select(columns?: string): FilterBuilder<Record<string, unknown>[]>;
  }

  export interface SupabaseClient {
    auth: {
      getUser(): Promise<{
        data: { user: AuthUser | null };
        error: SupabaseError | null;
      }>;
      admin: {
        deleteUser(
          uid: string,
        ): Promise<{ data: unknown; error: SupabaseError | null }>;
      };
    };
    from(table: string): TableClient;
  }

  export function createClient(
    supabaseUrl: string,
    supabaseKey: string,
    options?: Record<string, unknown>,
  ): SupabaseClient;
}
