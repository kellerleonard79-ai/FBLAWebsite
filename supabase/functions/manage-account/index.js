// Lets an admin set a member's password or delete their account.
//
// Both need the secret key, which must never be in the website's code, so they
// happen here on the server.

import { createClient } from "npm:@supabase/supabase-js@2.121.0";

// The website is on a different address than this function, so the browser
// needs these headers before it allows the request.
const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Content-Type": "application/json",
};

// Supabase provides these keys. The secret key skips the access rules.
const url = Deno.env.get("SUPABASE_URL");
const secretKey = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")).default;
const publishableKey = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")).default;
const options = { auth: { persistSession: false, autoRefreshToken: false } };

function answer(status, body) {
  return new Response(JSON.stringify(body), { status, headers });
}

// Asks the database as the person who sent the request, not with the secret key.
// That way the database knows who is asking.
async function isAllowed(request, memberId) {
  const asker = createClient(url, publishableKey, {
    ...options,
    global: { headers: { Authorization: request.headers.get("Authorization") } },
  });
  const { data, error } = await asker.rpc("can_manage_account", { member_id: memberId });
  if (error) throw error;
  return data;
}

async function setPassword(accounts, memberId, password) {
  if (typeof password !== "string" || password.length < 8) {
    return answer(400, { error: "use at least 8 characters." });
  }

  const { error } = await accounts.updateUserById(memberId, { password });
  // Supabase uses these two codes for a password that is too long or too weak.
  if ([400, 422].includes(error?.status)) {
    return answer(400, { error: "that password was not accepted. Choose a different one." });
  }
  if (error) throw error;
  return answer(200, { done: true });
}

// Deleting the login account also deletes the row in the members table.
async function deleteAccount(accounts, memberId) {
  const { error } = await accounts.deleteUser(memberId);
  if (error) throw error;
  return answer(200, { done: true });
}

Deno.serve(async (request) => {
  // Browsers send an OPTIONS request first to ask if the real one is allowed.
  if (request.method === "OPTIONS") return new Response(null, { headers });

  try {
    const { action, memberId, password } = await request.json();
    if (!(await isAllowed(request, memberId))) {
      return answer(403, { error: "you cannot do this to that account." });
    }

    const accounts = createClient(url, secretKey, options).auth.admin;
    if (action === "set-password") return await setPassword(accounts, memberId, password);
    if (action === "delete") return await deleteAccount(accounts, memberId);
    return answer(400, { error: "that action does not exist." });
  } catch (error) {
    // The real reason goes in the private server log, not to the browser.
    console.error("Managing an account failed:", error.message);
    return answer(500, { error: "something went wrong on the server." });
  }
});
