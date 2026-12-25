// Tests the private file storage with the made-up members in seed.sql.
// Start the local database first with: supabase start
// Then run: node --test supabase/tests/archive-files.test.js

import { test, before, after } from "node:test";
import assert from "node:assert/strict";

const PROJECT_URL = "http://127.0.0.1:54321";
const PUBLIC_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH";
const TWENTY_MB = 20 * 1024 * 1024;

let general, classOfficer, pending;
// The class officer's file. No item uses it, so nobody else may touch it.
let officerFile;

// Signs in with the made-up email, because the login function is tested elsewhere.
async function signIn(studentNumber) {
  const response = await fetch(`${PROJECT_URL}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: PUBLIC_KEY },
    body: JSON.stringify({
      email: `student${studentNumber}@example.com`, password: "test-password",
    }),
  });
  const answer = await response.json();
  return { id: answer.user.id, token: answer.access_token };
}

function askStorage(member, method, address, body) {
  return fetch(`${PROJECT_URL}/storage/v1/object/${address}`, {
    method,
    headers: {
      apikey: PUBLIC_KEY,
      Authorization: `Bearer ${member.token}`,
      "Content-Type": typeof body === "string" ? "application/json" : "text/plain",
    },
    body,
  });
}

function upload(member, path, size) {
  return askStorage(member, "POST", `archives/${path}`, new Uint8Array(size));
}

function askForLink(member, path) {
  return askStorage(member, "POST", `sign/archives/${path}`, JSON.stringify({ expiresIn: 60 }));
}

function removeFiles(member, paths) {
  return askStorage(member, "DELETE", "archives", JSON.stringify({ prefixes: paths }));
}

before(async () => {
  [general, classOfficer, pending] =
    await Promise.all(["900005", "900004", "900006"].map(signIn));
  officerFile = `${classOfficer.id}/test-file.txt`;
  assert.equal((await upload(classOfficer, officerFile, 5)).status, 200);
});

after(async () => {
  await removeFiles(classOfficer, [officerFile]);
});

test("a file over 20 MB is refused", async () => {
  const response = await upload(general, `${general.id}/too-big.txt`, TWENTY_MB + 1);
  assert.equal(response.ok, false);
});

test("a file of exactly 20 MB can be uploaded and then deleted", async () => {
  const path = `${general.id}/just-right.txt`;
  assert.equal((await upload(general, path, TWENTY_MB)).status, 200);
  assert.equal((await (await removeFiles(general, [path])).json()).length, 1);
  assert.equal((await askForLink(general, path)).ok, false);
});

test("a private link opens the file, but the plain address does not", async () => {
  const { signedURL } = await (await askForLink(classOfficer, officerFile)).json();
  assert.equal((await fetch(`${PROJECT_URL}/storage/v1${signedURL}`)).status, 200);

  const plainAddress = `${PROJECT_URL}/storage/v1/object/public/archives/${officerFile}`;
  assert.equal((await fetch(plainAddress)).ok, false);
});

test("nobody can open, write over, move, or delete someone else's file", async () => {
  assert.equal((await askForLink(general, officerFile)).ok, false);
  assert.equal((await upload(general, officerFile, 5)).ok, false);

  const move = await askStorage(general, "POST", "move", JSON.stringify({
    bucketId: "archives", sourceKey: officerFile, destinationKey: `${general.id}/stolen.txt`,
  }));
  assert.equal(move.ok, false);

  await removeFiles(general, [officerFile]);
  assert.equal((await askForLink(classOfficer, officerFile)).ok, true);
});

test("a pending member cannot upload or open files", async () => {
  assert.equal((await upload(pending, `${pending.id}/file.txt`, 5)).ok, false);
  assert.equal((await askForLink(pending, officerFile)).ok, false);
});
