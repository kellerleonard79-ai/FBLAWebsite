// Asks before deleting a task or one person's work, then deletes it and its files.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

// The function that runs if the member says yes. It returns true if it worked.
let confirmedDelete = null;
// Shows the change on the page afterward.
let showDeleted = null;

function openDeleteQuestion(title, name, warning, button) {
  document.querySelector("#delete-title").textContent = title;
  document.querySelector("#delete-name").textContent = name;
  document.querySelector("#delete-warning").textContent = warning;
  clearMessage(deleteMessage);
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

function askToDeleteTask(task, button) {
  confirmedDelete = () => deleteTask(task);
  showDeleted = () => showTaskChanges("Success: the task was deleted.");
  openDeleteQuestion("Delete this task?", task.title,
    "This also deletes all the work and files that people turned in. You cannot undo this.",
    button);
}

function askToDeleteWork(submission, name, button) {
  confirmedDelete = () => deleteWork(submission);
  showDeleted = () => showOpenTaskChanges("Success: the work was deleted.");
  openDeleteQuestion("Delete this work?", `From ${name}`,
    "This also deletes its file. You cannot undo this.", button);
}

// ---------- Deleting ----------

// The file goes first. If the next step fails, the work is still in the list, so
// someone can try again. The other way around, the file could be left behind.
async function deleteWork(submission) {
  if (submission.file_path) {
    const { error } = await database.storage.from("task-files").remove([submission.file_path]);
    if (error) {
      return false;
    }
  }

  // "single" gives an error if no row was deleted.
  const { error } = await database
    .from("task_submissions")
    .delete()
    .eq("id", submission.id)
    .select("id")
    .single();
  return !error;
}

// The database refuses to delete a task that still has work, so no file is ever
// left behind.
async function deleteTask(task) {
  // Someone may have turned something in after this page loaded, so look again.
  const { data: work, error } = await database
    .from("task_submissions").select("id, file_path").eq("task_id", task.id);
  if (error) {
    return false;
  }

  for (const submission of work) {
    if (!await deleteWork(submission)) {
      return false;
    }
  }

  const { error: taskError } = await database
    .from("tasks").delete().eq("id", task.id).select("id").single();
  return !taskError;
}

async function deleteConfirmed() {
  showMessage(deleteMessage, "info", "Deleting. This may take a minute.");
  if (!await confirmedDelete()) {
    showMessage(deleteMessage, "error",
      "Error: this was not fully deleted. Check your internet and try again. If it still " +
      "does not work, reload the page.");
    return false;
  }

  deleteDialog.close();
  await showDeleted();
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteConfirmed);
setUpClosing(deleteDialog, document.querySelector("#delete-cancel"));
