// Tests the private endorsement files with the made-up members in seed.sql.
// Start the local database first with: supabase start
// Then run: node --test supabase/tests/endorsement-files.test.js

import { test, before, after } from "node:test";
import assert from "node:assert/strict";

const PROJECT_URL = "http://127.0.0.1:54321";
const PUBLIC_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH";
const TEN_MB = 10 * 1024 * 1024;

let general, officer, admin, pending;
// The officer's file. No application uses it, so nobody else may open it.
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

function askStorage(member, method, address, body, type = "application/json") {
  return fetch(`${PROJECT_URL}/storage/v1/object/${address}`, {
    method,
    headers: {
      apikey: PUBLIC_KEY, Authorization: `Bearer ${member.token}`, "Content-Type": type,
    },
    body,
  });
}

function upload(member, path, size, type = "application/pdf") {
  return askStorage(member, "POST", `endorsements/${path}`, new Uint8Array(size), type);
}

function askForLink(member, path) {
  return askStorage(member, "POST", `sign/endorsements/${path}`, JSON.stringify({ expiresIn: 60 }));
}

function removeFiles(member, paths) {
  return askStorage(member, "DELETE", "endorsements", JSON.stringify({ prefixes: paths }));
}

before(async () => {
  [general, officer, admin, pending] =
    await Promise.all(["900005", "900004", "900002", "900006"].map(signIn));
  officerFile = `${officer.id}/test-file.pdf`;
  assert.equal((await upload(officer, officerFile, 5)).status, 200);
});

after(async () => {
  await removeFiles(officer, [officerFile]);
});

test("a file over 10 MB is refused", async () => {
  assert.equal((await upload(general, `${general.id}/too-big.pdf`, TEN_MB + 1)).ok, false);
});

test("a file of exactly 10 MB can be uploaded and then deleted", async () => {
  const path = `${general.id}/just-right.pdf`;
  assert.equal((await upload(general, path, TEN_MB)).status, 200);
  assert.equal((await (await removeFiles(general, [path])).json()).length, 1);
  assert.equal((await askForLink(general, path)).ok, false);
});

test("only PDF, JPG, and PNG files are allowed", async () => {
  for (const type of ["text/html", "image/svg+xml", "application/zip"]) {
    assert.equal((await upload(general, `${general.id}/wrong-type`, 5, type)).ok, false, type);
  }
});

test("a private link opens the file, but the plain address does not", async () => {
  const { signedURL } = await (await askForLink(officer, officerFile)).json();
  assert.equal((await fetch(`${PROJECT_URL}/storage/v1${signedURL}`)).status, 200);

  const plainAddress = `${PROJECT_URL}/storage/v1/object/public/endorsements/${officerFile}`;
  assert.equal((await fetch(plainAddress)).ok, false);
});

test("nobody can open, write over, move, or delete someone else's file", async () => {
  // The admin is refused too, because this file is not part of an application.
  assert.equal((await askForLink(general, officerFile)).ok, false);
  assert.equal((await askForLink(admin, officerFile)).ok, false);
  assert.equal((await upload(general, officerFile, 5)).ok, false);

  const move = await askStorage(general, "POST", "move", JSON.stringify({
    bucketId: "endorsements", sourceKey: officerFile, destinationKey: `${general.id}/stolen.pdf`,
  }));
  assert.equal(move.ok, false);

  await removeFiles(general, [officerFile]);
  assert.equal((await askForLink(officer, officerFile)).ok, true);
});

test("a pending member cannot upload or open files", async () => {
  assert.equal((await upload(pending, `${pending.id}/file.pdf`, 5)).ok, false);
  assert.equal((await askForLink(pending, officerFile)).ok, false);
});
