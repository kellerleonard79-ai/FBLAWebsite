// Asks before deleting a task or one person's work, then deletes it and its files.
// js/delete-dialog.js has the pop-up.

function askToDeleteTask(task, button) {
  openDeleteQuestion({
    title: "Delete this task?",
    name: task.title,
    warning: "This also deletes all the work and files that people turned in. You cannot " +
      "undo this.",
    action: () => showProgress(() => deleteTask(task)),
    showChanges: () => showTaskChanges("Success: the task was deleted."),
  }, button);
}

function askToDeleteWork(submission, name, button) {
  openDeleteQuestion({
    title: "Delete this work?",
    name: `From ${name}`,
    warning: "This also deletes its file. You cannot undo this.",
    action: () => showProgress(() => deleteWork(submission)),
    showChanges: () => showOpenTaskChanges("Success: the work was deleted."),
  }, button);
}

// ---------- Deleting ----------

// Deleting many files can be slow, so this says that it is working. "deleteFiles" is one
// of the two functions below. They return true if everything was deleted.
async function showProgress(deleteFiles) {
  showMessage(deleteMessage, "info", "Deleting. This may take a minute.");
  if (await deleteFiles()) {
    return "";
  }
  return "Error: this was not fully deleted. Check your internet and try again. If it still " +
    "does not work, reload the page.";
}

// The file goes first. If the next step fails, the work is still in the list, so
// someone can try again. The other way around, the file could be left behind.
async function deleteWork(submission) {
  if (submission.file_path) {
    const { error } = await database.storage.from("task-files").remove([submission.file_path]);
    if (error) {
      return false;
    }
  }

  const { error } = await deleteRow("task_submissions", submission.id);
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

  const { error: taskError } = await deleteRow("tasks", task.id);
  return !taskError;
}
