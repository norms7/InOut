import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return new Response(JSON.stringify({ error: 'Missing bearer token.' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';

    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: userData, error: userError } = await supabase.auth.getUser();
    if (userError || !userData?.user) {
      return new Response(JSON.stringify({ error: 'Unauthorized session.' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const userId = userData.user.id;

    const [profileRes, settingsRes, walletsRes, categoriesRes, budgetsRes, txRes] =
      await Promise.all([
        supabase.from('profiles').select('*').eq('id', userId).maybeSingle(),
        supabase.from('user_settings').select('*').eq('user_id', userId).maybeSingle(),
        supabase.from('wallets').select('*').eq('user_id', userId).order('sort_order'),
        supabase.from('categories').select('*').eq('user_id', userId).order('name'),
        supabase.from('budgets').select('*').eq('user_id', userId).order('period_month'),
        supabase.from('transactions').select('*').eq('user_id', userId).order('tx_date', { ascending: false }),
      ]);

    const firstError =
      profileRes.error ??
      settingsRes.error ??
      walletsRes.error ??
      categoriesRes.error ??
      budgetsRes.error ??
      txRes.error;

    if (firstError) {
      return new Response(JSON.stringify({ error: firstError.message }), {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const payload = {
      exported_at: new Date().toISOString(),
      app: 'InOut — Personal Finance & Wallet Tracker',
      user_id: userId,
      profile: profileRes.data,
      settings: settingsRes.data,
      wallets: walletsRes.data ?? [],
      categories: categoriesRes.data ?? [],
      budgets: budgetsRes.data ?? [],
      transactions: txRes.data ?? [],
    };

    return new Response(JSON.stringify(payload, null, 2), {
      status: 200,
      headers: {
        ...corsHeaders,
        'Content-Type': 'application/json',
        'Content-Disposition': `attachment; filename="inout-export-${userId}.json"`,
      },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({ error: err instanceof Error ? err.message : 'Unexpected export error' }),
      {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      },
    );
  }
});
