// The pop-up form that adds or edits a task. js/assignment-people.js picks the
// people, and must load first.

const taskDialog = document.querySelector("#task-dialog");
const taskForm = document.querySelector("#task-form");
const taskMessage = document.querySelector("#task-message");
const taskFields = taskForm.elements;

// The task being edited. It is null while adding a new one.
let editedTask = null;

// ---------- Opening the form ----------

function showCommitteeChoices() {
  const field = taskFields["task-committee"];
  field.replaceChildren(new Option("No committee", ""));
  committees.forEach((committee) => field.add(new Option(committee.name, committee.id)));
}

function prepareTaskForm(task) {
  editedTask = task;
  resetForm(taskForm, taskMessage);
  document.querySelector("#task-dialog-title").textContent = task ? "Edit task" : "Add a task";
  showCommitteeChoices();
  if (task) {
    taskFields["task-title"].value = task.title;
    taskFields["task-description"].value = task.description;
    taskFields["task-due"].value = task.due_date || "";
    taskFields["task-committee"].value = task.committee_id || "";
    taskFields["task-who"].value = task.everyone_must_submit ? "everyone" : "one";
  }
  preparePeople(task);
}

function openTaskForm(task, button) {
  prepareTaskForm(task);
  button.dataset.opens = "task-dialog";
  openDialog(button);
}

// ---------- Saving ----------

// P0001 is the database's code for an error message that we wrote ourselves in
// 009_assignments.sql.
function describeSaveError(error) {
  if (error.code === "P0001") {
    return `Error: ${error.message} Reload the page to see the newest changes.`;
  }
  return "Error: this task was not saved. Check your internet and try again. If it still " +
    "does not work, reload the page.";
}

// The database saves the task and its people together, so one is never saved
// without the other.
async function saveTask() {
  const { error } = await database.rpc("save_task", {
    which_task: editedTask ? editedTask.id : null,
    new_title: taskFields["task-title"].value.trim(),
    new_description: taskFields["task-description"].value.trim(),
    // The database needs null, not empty text, for a field that was left out.
    new_due_date: taskFields["task-due"].value || null,
    new_committee_id: taskFields["task-committee"].value || null,
    new_everyone_must_submit: taskFields["task-who"].value === "everyone",
    people: pickedPeople.map((person) => person.member_id),
  });
  if (error) {
    showMessage(taskMessage, "error", describeSaveError(error));
    return false;
  }

  taskDialog.close();
  await showTaskChanges("Success: the task was saved.");
  return false;
}

setUpForm(taskForm, taskMessage, saveTask);
setUpClosing(taskDialog, document.querySelector("#task-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-task-button").addEventListener("click", () => prepareTaskForm(null));
