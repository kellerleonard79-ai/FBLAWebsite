// The pop-up form where a member turns in work: text, a file, or both.

const workDialog = document.querySelector("#work-dialog");
const workForm = document.querySelector("#work-form");
const workMessage = document.querySelector("#work-message");
const workText = document.querySelector("#work-text");
const workFile = document.querySelector("#work-file");

let workTask = null;

// ---------- Checking the fields ----------

// js/forms.js shows the error. Any text in setCustomValidity makes the browser
// count the field as wrong.
function checkWork() {
  const file = workFile.files[0];
  if (file && file.size > largestFile) {
    workFile.dataset.error = "choose a file that is 20 MB or smaller.";
    workFile.setCustomValidity("too big");
  } else if (!file && workText.value.trim() === "") {
    workFile.dataset.error = "type something above, or choose a file.";
    workFile.setCustomValidity("empty");
  } else {
    workFile.setCustomValidity("");
  }
}

function openWorkForm(task, button) {
  workTask = task;
  resetForm(workForm, workMessage);
  document.querySelector("#work-task").textContent = task.title;
  checkWork();
  button.dataset.opens = "work-dialog";
  openDialog(button);
}

// ---------- Saving ----------

// The database only accepts files in this folder: the task's id, then the member's.
function makeFilePath(file) {
  return `${workTask.id}/${currentMember.id}/${makeSafeName(file)}`;
}

function showWorkError() {
  showMessage(workMessage, "error",
    "Error: your work was not turned in. Check your internet and try again. If it still " +
    "does not work, reload the page.");
}

// Leaves nothing behind after a failed save. The internet may have failed after the
// work was saved, so this deletes the work too, and not only its file.
async function undoSave(filePath) {
  await database.from("task_submissions").delete().eq("file_path", filePath);
  await database.storage.from("task-files").remove([filePath]);
}

async function turnInWork() {
  const row = { task_id: workTask.id, body: workText.value.trim() };
  const file = workFile.files[0];

  if (file) {
    showMessage(workMessage, "info", "Uploading the file. This may take a minute.");
    row.file_path = makeFilePath(file);
    const { error } = await database.storage.from("task-files").upload(row.file_path, file);
    if (error) {
      showWorkError();
      return false;
    }
  }

  const { error } = await saveRow("task_submissions", row, null);
  if (error) {
    if (file) {
      await undoSave(row.file_path);
    }
    showWorkError();
    return false;
  }

  workDialog.close();
  await showTaskChanges("Success: your work was turned in.");
  return false;
}

workText.addEventListener("input", checkWork);
workFile.addEventListener("change", checkWork);
setUpForm(workForm, workMessage, turnInWork);
setUpClosing(workDialog, document.querySelector("#work-cancel"));
