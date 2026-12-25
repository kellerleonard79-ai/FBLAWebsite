// Signs a member in with a student number and password.
//
// Supabase signs people in by email. The lookup from student number to email
// happens here on the server, so the browser never sees anyone's email.

import { createClient } from "npm:@supabase/supabase-js@2.121.0";

// The website is on a different address than this function, so the browser
// needs these headers before it allows the request.
const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Content-Type": "application/json",
};

// Every failure gives this same answer. A different one for "no such student
// number" would tell people which numbers are real.
const FAILED_MESSAGE =
  "Could not sign in. Check your student number and password. " +
  "If you just signed up, confirm your email first.";

// Real student numbers take longer to check than fake ones. Making every
// failure take at least this long hides the difference.
const FAILED_WAIT_MS = 1500;

// Supabase provides these keys. The secret key skips the access rules, so it
// must stay in this function and never go in the website's code.
const url = Deno.env.get("SUPABASE_URL");
const secretKey = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")).default;
const publishableKey = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")).default;
const options = { auth: { persistSession: false, autoRefreshToken: false } };

async function findEmail(studentNumber) {
  const admin = createClient(url, secretKey, options);

  const { data: member, error } = await admin
    .from("members")
    .select("id")
    .eq("student_number", studentNumber)
    .maybeSingle();
  if (error) throw error;
  if (!member) return null;

  // Use the login account's email, because the copy in members could be old.
  const { data, error: accountError } = await admin.auth.admin.getUserById(member.id);
  if (accountError) throw accountError;
  return data.user.email;
}

async function signIn(studentNumber, password) {
  // For an unknown number, still try a fake email so both cases do the same work.
  const email = (await findEmail(studentNumber)) ?? "nobody@example.com";

  const client = createClient(url, publishableKey, options);
  const { data, error } = await client.auth.signInWithPassword({ email, password });
  if (error) throw error;
  return data.session;
}

function wait(milliseconds) {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

Deno.serve(async (request) => {
  // Browsers send an OPTIONS request first to ask if the real one is allowed.
  if (request.method === "OPTIONS") return new Response(null, { headers });

  const startTime = Date.now();
  try {
    const { studentNumber, password } = await request.json();
    const session = await signIn(studentNumber, password);

    // Send only the tokens. The full session also contains the email.
    const tokens = {
      access_token: session.access_token,
      refresh_token: session.refresh_token,
    };
    return new Response(JSON.stringify(tokens), { headers });
  } catch (error) {
    // The real reason goes in the private server log, not to the visitor.
    console.error("Login failed:", error.message);

    await wait(FAILED_WAIT_MS - (Date.now() - startTime));
    return new Response(JSON.stringify({ error: FAILED_MESSAGE }), { status: 401, headers });
  }
});
