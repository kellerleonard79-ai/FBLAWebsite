// Shows who is on one task and the work they turned in, and opens the files.

const taskSection = document.querySelector("#task-section");
const openTaskTitle = document.querySelector("#open-task-title");
const openTaskMessage = document.querySelector("#open-task-message");

// The id of the task that is showing, or null.
let openTaskId = null;

function makePersonRow(person, task) {
  const row = document.createElement("li");
  row.className = "space-small";
  row.append(`${person.full_name} `);
  if (hasTurnedIn(task, person.member_id)) {
    addLabel(row, "Turned in", "label-success");
  } else if (task.everyone_must_submit) {
    addLabel(row, "Not turned in", "");
  }
  return row;
}

// Removes the folders and the 36-letter random id from "task/member/id-plan.pdf".
function getFileName(path) {
  const idAndName = path.split("/").at(-1);
  // The id has 36 letters, and the dash after it makes 37.
  return idAndName.slice(37);
}

function makeWorkCard(submission) {
  // The name is empty if the member deleted their account.
  const name = submission.submitted_by_name || "A former member";
  const time = new Date(submission.submitted_at).toLocaleString("en-US",
    { dateStyle: "medium", timeStyle: "short" });

  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h4", name).className = "card-heading";
  addText(card, "p", `Turned in ${time}`);
  if (submission.body) {
    addText(card, "p", submission.body).className = "typed-text";
  }

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  if (submission.file_path) {
    const fileName = getFileName(submission.file_path);
    addText(card, "p", `File: ${fileName}`);
    addButton(buttons, "Open file", `${fileName}, from ${name}`, () =>
      openStoredFile("task-files", submission.file_path, "this file", openTaskMessage));
  }
  // The database checks this too. Here it only decides if the button shows.
  if (canAssign() || submission.member_id === currentMember.id) {
    addButton(buttons, "Delete", `work from ${name}, ${time}`,
      (button) => askToDeleteWork(submission, name, button));
  }
  card.append(buttons);
  return card;
}

function showOpenTask(task) {
  const work = task.task_submissions;
  openTaskTitle.textContent = `Task: ${task.title}`;
  document.querySelector("#people-list")
    .replaceChildren(...task.roster.map((person) => makePersonRow(person, task)));
  document.querySelector("#no-people").hidden = task.roster.length > 0;
  document.querySelector("#work-list").replaceChildren(...work.map(makeWorkCard));
  document.querySelector("#no-work").hidden = work.length > 0;
}

// Runs when someone presses "People and work" on a task's card.
function openTask(task) {
  openTaskId = task.id;
  clearMessage(openTaskMessage);
  showOpenTask(task);
  taskSection.hidden = false;
  // This is below the cards, so take everyone there.
  openTaskTitle.focus();
}

// The task may have changed, or be gone, after a save or delete.
function refreshOpenTask() {
  const task = tasks.find((one) => one.id === openTaskId);
  if (task) {
    showOpenTask(task);
  } else {
    openTaskId = null;
    taskSection.hidden = true;
  }
}
