// Starts the assignments page: loads the tasks, and shows changes after a save or
// delete. The rest is in the other files that start with "assignment-".
//
// Members typed most of what this page shows, so these files only use
// textContent for it, never innerHTML. That way typed code cannot run.

const tasksMessage = document.querySelector("#tasks-message");

// The other assignment files use these two. Each task comes with its people, called
// "roster", and its work, called "task_submissions".
let currentMember = null;
let tasks = [];

// The database checks this too. Here it only decides which buttons to show.
function canAssign() {
  return currentMember.permissions.includes("assign_tasks");
}

// Old officers still see every task for 4 weeks after their term ends.
function canSeeAllTasks() {
  return canAssign() || findOldTerm(currentMember, "assign_tasks") !== undefined;
}

function askForTasks() {
  return database
    .from("tasks")
    .select("*, roster, added_by_name, committees(name), " +
      "task_submissions(*, submitted_by_name)")
    // Tasks with no due date go last.
    .order("due_date", { nullsFirst: false })
    .order("added_at")
    .order("submitted_at", { referencedTable: "task_submissions" });
}

async function loadTasks() {
  // Officers also need the newest list of members. With an old list, editing a task
  // could take someone off it by mistake.
  const [taskRows, hasPeople] = await Promise.all([
    askForTasks(),
    canAssign() ? loadPeopleChoices() : true,
  ]);
  if (taskRows.error || !hasPeople) {
    showMessage(tasksMessage, "error",
      "Error: the tasks could not load. Check your internet and reload the page.");
    return;
  }

  tasks = taskRows.data;
  document.querySelector("#add-task").hidden = !canAssign();
  document.querySelector("#other-tasks").hidden = !canSeeAllTasks();
  showTasks();
  refreshOpenTask();
}

// These two load everything again after a change. The button that was pressed is
// gone, so they move keyboard focus to the heading above the change.
async function showTaskChanges(text) {
  clearMessage(openTaskMessage);
  showMessage(tasksMessage, "success", text);
  await loadTasks();
  focusHeading(document.querySelector("#tasks-title"), tasksMessage);
}

async function showOpenTaskChanges(text) {
  clearMessage(tasksMessage);
  showMessage(openTaskMessage, "success", text);
  await loadTasks();
  focusHeading(openTaskTitle, openTaskMessage);
}

// Every approved member may use this page. The database sends only the tasks that
// they are on, or every task for officers and old officers.
async function startAssignments() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  const oldTerm = findOldTerm(currentMember, "assign_tasks");
  if (oldTerm) {
    showOldAccess(oldTerm, "other people's tasks and work");
  }
  await loadTasks();
}

startAssignments();
