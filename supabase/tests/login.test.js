// Tests the login function with the made-up members in seed.sql.
// Start the local database first with: supabase start
// Then run: node --test supabase/tests/login.test.js

import { test } from "node:test";
import assert from "node:assert/strict";
import { describeFailure } from "../functions/login/failure.js";

const LOGIN_URL = "http://127.0.0.1:54321/functions/v1/login";

async function login(body) {
  const startTime = Date.now();
  const response = await fetch(LOGIN_URL, { method: "POST", body: JSON.stringify(body) });
  const text = await response.text();
  return { status: response.status, text, milliseconds: Date.now() - startTime };
}

test("the right password logs a member in", async () => {
  const result = await login({ studentNumber: "900005", password: "test-password" });
  assert.equal(result.status, 200);
  assert.deepEqual(Object.keys(JSON.parse(result.text)), ["access_token", "refresh_token"]);
  assert.ok(!result.text.includes("@"));
});

test("a wrong password and an unknown student number look the same", async () => {
  const wrongPassword = await login({ studentNumber: "900005", password: "wrong" });
  const unknownNumber = await login({ studentNumber: "111111", password: "wrong" });

  assert.equal(wrongPassword.status, 401);
  assert.equal(unknownNumber.status, 401);
  assert.equal(wrongPassword.text, unknownNumber.text);
  assert.ok(!wrongPassword.text.includes("@"));

  // Both must wait, or the faster answer would give away the unknown number.
  assert.ok(wrongPassword.milliseconds >= 1500);
  assert.ok(unknownNumber.milliseconds >= 1500);
});

test("missing or strange input gets the same answer", async () => {
  const results = await Promise.all([
    login({ studentNumber: "900005", password: "wrong" }),
    login({}),
    login(null),
    login({ studentNumber: "900005" }),
    login({ studentNumber: { a: 1 }, password: "x" }),
  ]);
  for (const result of results) {
    assert.equal(result.status, 401);
    assert.equal(result.text, results[0].text);
  }
});

// The copy on your computer has no limit to reach, so this gives the function's own
// code the same error that Supabase sends.
test("a crowd gets its own answer, which does not mention the student number", () => {
  const busy = describeFailure({ status: 429, message: "Request rate limit reached" });
  assert.equal(busy.status, 429);
  assert.equal(busy.message, "too many people are logging in. Wait a minute and try again.");

  const wrongPassword = describeFailure({ status: 400, message: "Invalid login credentials" });
  assert.equal(wrongPassword.status, 401);
  assert.notEqual(wrongPassword.message, busy.message);
});

// Shows the function can handle a crowd. It does not test the live project's
// login limit, because the copy on your computer ignores that limit.
test("a whole meeting of 100 people can log in at once", async () => {
  const logins = [];
  for (let i = 0; i < 100; i++) {
    logins.push(login({ studentNumber: "900005", password: "test-password" }));
  }
  const results = await Promise.all(logins);
  const failures = results.filter((result) => result.status !== 200);
  assert.equal(failures.length, 0);
});
