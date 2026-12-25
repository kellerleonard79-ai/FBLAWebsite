// Tests the files that members turn in, with the made-up members in seed.sql.
// Start the local database first with: supabase start
// Then run: node --test supabase/tests/task-files.test.js

import { test, before, after } from "node:test";
import assert from "node:assert/strict";

const PROJECT_URL = "http://127.0.0.1:54321";
const PUBLIC_KEY = "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH";
const TWENTY_MB = 20 * 1024 * 1024;

// The general member and the secretary are on the task. The officer made it, and the
// applicant is not on it.
let officer, general, secretary, applicant, pending;
let taskId;
// The secretary's two files. Only the first one is turned in.
let turnedInFile, unusedFile;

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

function ask(member, method, address, body) {
  return fetch(`${PROJECT_URL}/${address}`, {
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
  return ask(member, "POST", `storage/v1/object/task-files/${path}`, new Uint8Array(size));
}

function askForLink(member, path) {
  return ask(member, "POST", `storage/v1/object/sign/task-files/${path}`,
    JSON.stringify({ expiresIn: 60 }));
}

function removeFiles(member, paths) {
  return ask(member, "DELETE", "storage/v1/object/task-files", JSON.stringify({ prefixes: paths }));
}

function deleteRows(member, address) {
  return ask(member, "DELETE", `rest/v1/${address}`);
}

before(async () => {
  [officer, general, secretary, applicant, pending] =
    await Promise.all(["900004", "900005", "900009", "900007", "900006"].map(signIn));

  const task = await ask(officer, "POST", "rest/v1/rpc/save_task", JSON.stringify({
    which_task: null, new_title: "File test", new_description: "", new_due_date: null,
    new_committee_id: null, new_everyone_must_submit: true, people: [general.id, secretary.id],
  }));
  taskId = await task.json();

  turnedInFile = `${taskId}/${secretary.id}/turned-in.txt`;
  unusedFile = `${taskId}/${secretary.id}/unused.txt`;
  assert.equal((await upload(secretary, turnedInFile, 5)).status, 200);
  assert.equal((await upload(secretary, unusedFile, 5)).status, 200);
  const work = await ask(secretary, "POST", "rest/v1/task_submissions",
    JSON.stringify({ task_id: taskId, file_path: turnedInFile }));
  assert.equal(work.status, 201);
});

after(async () => {
  await removeFiles(officer, [turnedInFile, unusedFile]);
  await deleteRows(officer, `task_submissions?task_id=eq.${taskId}`);
  await deleteRows(officer, `tasks?id=eq.${taskId}`);
});

test("a file over 20 MB is refused", async () => {
  const response = await upload(general, `${taskId}/${general.id}/too-big.txt`, TWENTY_MB + 1);
  assert.equal(response.ok, false);
});

test("a member can upload a file of exactly 20 MB and then delete it", async () => {
  const path = `${taskId}/${general.id}/just-right.txt`;
  assert.equal((await upload(general, path, TWENTY_MB)).status, 200);
  assert.equal((await (await removeFiles(general, [path])).json()).length, 1);
  assert.equal((await askForLink(general, path)).ok, false);
});

test("people on the task open a file with a private link, but the plain one fails", async () => {
  const { signedURL } = await (await askForLink(general, turnedInFile)).json();
  assert.equal((await fetch(`${PROJECT_URL}/storage/v1${signedURL}`)).status, 200);

  const plainAddress = `${PROJECT_URL}/storage/v1/object/public/task-files/${turnedInFile}`;
  assert.equal((await fetch(plainAddress)).ok, false);
});

test("nobody else can open a file that has not been turned in, except officers", async () => {
  assert.equal((await askForLink(general, unusedFile)).ok, false);
  assert.equal((await askForLink(officer, unusedFile)).ok, true);
});

test("someone who is not on the task, or is pending, cannot open or upload files", async () => {
  for (const member of [applicant, pending]) {
    assert.equal((await askForLink(member, turnedInFile)).ok, false);
    assert.equal((await upload(member, `${taskId}/${member.id}/file.txt`, 5)).ok, false);
  }
});

test("nobody can write over, move, or delete someone else's file", async () => {
  assert.equal((await upload(general, turnedInFile, 5)).ok, false);

  const move = await ask(general, "POST", "storage/v1/object/move", JSON.stringify({
    bucketId: "task-files", sourceKey: turnedInFile,
    destinationKey: `${taskId}/${general.id}/stolen.txt`,
  }));
  assert.equal(move.ok, false);

  await removeFiles(general, [turnedInFile]);
  assert.equal((await askForLink(secretary, turnedInFile)).ok, true);
});

test("a task cannot be deleted while someone's file is turned in", async () => {
  assert.equal((await deleteRows(officer, `tasks?id=eq.${taskId}`)).status, 409);
});
