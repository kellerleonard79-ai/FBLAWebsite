// Tests the constitution's file storage with the made-up members in seed.sql.
// Start the local database first with: supabase start
// Then run: node --test supabase/tests/constitution-file.test.js

import { test, before, after } from "node:test";
import assert from "node:assert/strict";

const PROJECT_URL = "http://127.0.0.1:54321";
const PUBLIC_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH";
const TEN_MB = 10 * 1024 * 1024;
const PDF = "application/pdf";

// A name that is very unlikely to belong to a real file.
const path = `constitution-${Date.now()}.pdf`;
let admin, executive;

// Signs in with the made-up email, because the login function is tested elsewhere.
async function signIn(studentNumber) {
  const response = await fetch(`${PROJECT_URL}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: PUBLIC_KEY },
    body: JSON.stringify({
      email: `student${studentNumber}@example.com`, password: "test-password",
    }),
  });
  return (await response.json()).access_token;
}

function askStorage(token, method, address, type, body) {
  return fetch(`${PROJECT_URL}/storage/v1/object/${address}`, {
    method,
    headers: { apikey: PUBLIC_KEY, Authorization: `Bearer ${token}`, "Content-Type": type },
    body,
  });
}

function upload(token, name, type, size) {
  return askStorage(token, "POST", `constitution/${name}`, type, new Uint8Array(size));
}

function removeFile(token) {
  return askStorage(token, "DELETE", "constitution", "application/json",
    JSON.stringify({ prefixes: [path] }));
}

function openAsVisitor() {
  return fetch(`${PROJECT_URL}/storage/v1/object/public/constitution/${path}`);
}

before(async () => {
  [admin, executive] = await Promise.all(["900002", "900003"].map(signIn));
  assert.equal((await upload(admin, path, PDF, 5)).status, 200);
});

after(() => removeFile(admin));

test("a visitor can open the constitution", async () => {
  const response = await openAsVisitor();
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("content-type"), PDF);
});

test("the wrong kind of file is refused", async () => {
  assert.equal((await upload(admin, "constitution-1.pdf", "text/html", 5)).ok, false);
  assert.equal((await upload(admin, "constitution-1.html", PDF, 5)).ok, false);
});

test("a file over 10 MB is refused", async () => {
  assert.equal((await upload(admin, "constitution-1.pdf", PDF, TEN_MB + 1)).ok, false);
});

test("someone who is not an admin cannot upload, replace, or delete it", async () => {
  assert.equal((await upload(executive, "constitution-1.pdf", PDF, 5)).ok, false);
  assert.equal((await upload(executive, path, PDF, 5)).ok, false);
  await removeFile(executive);
  assert.equal((await openAsVisitor()).status, 200);
});
