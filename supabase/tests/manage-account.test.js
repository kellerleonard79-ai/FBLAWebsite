// Tests the manage-account function with the made-up members in seed.sql.
// It makes its own extra member, then deletes them.
// Start the local database first with: supabase start
// Then run: node --test supabase/tests/manage-account.test.js

import { test, before, after } from "node:test";
import assert from "node:assert/strict";

const PROJECT_URL = "http://127.0.0.1:54321";
const PUBLIC_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH";
const TEST_EMAIL = "delete-me@example.com";

let adviser, admin, general, pending;
// The extra member's id.
let extraId;

async function askAuth(address, body) {
  const response = await fetch(`${PROJECT_URL}/auth/v1/${address}`, {
    method: "POST",
    headers: { apikey: PUBLIC_KEY },
    body: JSON.stringify(body),
  });
  return { status: response.status, answer: await response.json() };
}

async function signIn(studentNumber) {
  const { answer } = await askAuth("token?grant_type=password", {
    email: `student${studentNumber}@example.com`, password: "test-password",
  });
  return { id: answer.user?.id, token: answer.access_token };
}

async function manage(member, body) {
  const response = await fetch(`${PROJECT_URL}/functions/v1/manage-account`, {
    method: "POST",
    headers: { apikey: PUBLIC_KEY, Authorization: `Bearer ${member.token}` },
    body: JSON.stringify(body),
  });
  return response.status;
}

before(async () => {
  [adviser, admin, general, pending] =
    await Promise.all(["900001", "900002", "900005", "900006"].map(signIn));
  const { answer } = await askAuth("signup", {
    email: TEST_EMAIL,
    password: "test-password",
    data: { student_number: "990001", full_name: "Delete Me", grade: 9 },
  });
  extraId = answer.id;
  assert.ok(extraId);
});

// Does nothing if the last test already deleted the extra member.
after(() => manage(admin, { action: "delete", memberId: extraId }));

test("only admins can use it", async () => {
  for (const member of [general, pending, { token: PUBLIC_KEY }, { token: "made-up" }]) {
    for (const action of ["delete", "set-password"]) {
      const status = await manage(member, { action, memberId: extraId, password: "new-password" });
      assert.ok(status >= 400, `${action} gave ${status}`);
    }
  }
});

test("nobody can touch the adviser or their own account", async () => {
  const body = { password: "hacked-password" };
  for (const action of ["delete", "set-password"]) {
    assert.equal(await manage(admin, { ...body, action, memberId: adviser.id }), 403);
    assert.equal(await manage(admin, { ...body, action, memberId: admin.id }), 403);
    assert.equal(await manage(adviser, { ...body, action, memberId: adviser.id }), 403);
  }
  assert.ok((await signIn("900001")).token);
  assert.ok((await signIn("900002")).token);
});

test("strange requests are refused", async () => {
  assert.equal(await manage(admin, { action: "made-up", memberId: extraId }), 400);
  assert.equal(await manage(admin, { action: "set-password", memberId: extraId }), 400);
  const shortPassword = { action: "set-password", memberId: extraId, password: "short" };
  assert.equal(await manage(admin, shortPassword), 400);
  assert.equal(await manage(admin, { action: "delete", memberId: "not-an-id" }), 500);
  assert.equal(await manage(admin, null), 500);
  // Longer than Supabase allows.
  const password = "x".repeat(100);
  assert.equal(await manage(admin, { action: "set-password", memberId: extraId, password }), 400);
});

// The extra member never opened the link in their email, so they cannot log in. But
// the login service only says "email_not_confirmed" when the password is right.
test("an admin can set a password", async () => {
  const password = "temporary-password";
  assert.equal(await manage(admin, { action: "set-password", memberId: extraId, password }), 200);

  const address = "token?grant_type=password";
  const oldTry = await askAuth(address, { email: TEST_EMAIL, password: "test-password" });
  const newTry = await askAuth(address, { email: TEST_EMAIL, password });
  assert.equal(oldTry.answer.error_code, "invalid_credentials");
  assert.equal(newTry.answer.error_code, "email_not_confirmed");
});

test("an admin can delete an account, and its details are gone", async () => {
  assert.equal(await manage(admin, { action: "delete", memberId: extraId }), 200);

  const response = await fetch(`${PROJECT_URL}/rest/v1/members?id=eq.${extraId}`, {
    headers: { apikey: PUBLIC_KEY, Authorization: `Bearer ${admin.token}` },
  });
  assert.deepEqual(await response.json(), []);
  assert.equal(await manage(admin, { action: "delete", memberId: extraId }), 403);
});
