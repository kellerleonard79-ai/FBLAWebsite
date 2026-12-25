// Shows each task as a card, and decides if it is finished or overdue.

// ---------- Finished and overdue ----------

function hasTurnedIn(task, memberId) {
  return task.task_submissions.some((submission) => submission.member_id === memberId);
}

function isFinished(task) {
  if (!task.everyone_must_submit) {
    return task.task_submissions.length > 0;
  }
  // "every" is also true for an empty list, so check that someone is on the task.
  return task.roster.length > 0 &&
    task.roster.every((person) => hasTurnedIn(task, person.member_id));
}

// A finished task is never overdue, even after its due date.
function isOverdue(task) {
  return task.due_date !== null && task.due_date < getToday() && !isFinished(task);
}

function isMine(task) {
  return task.roster.some((person) => person.member_id === currentMember.id);
}

// ---------- Short list ----------

// The dashboard and the Officer Handoff page use these two.

// When everyone must turn something in, a task can be unfinished because of other
// people. Members who already did their part have nothing left to do.
function needsMyWork(task) {
  return isMine(task) && !isFinished(task) && !hasTurnedIn(task, currentMember.id);
}

function addTaskLine(list, task) {
  const item = addText(list, "li", `${task.title} `);
  if (isOverdue(task)) {
    addLabel(item, "Overdue", "label-error");
  }
  const dueText = task.due_date ? `Due ${formatDate(task.due_date)}` : "No due date";
  item.append(document.createElement("br"), dueText);
}

// ---------- Cards ----------

function addLabel(parent, text, labelClass) {
  addText(parent, "span", text).className = `label ${labelClass}`;
  // Keeps a space between two labels.
  parent.append(" ");
}

function addLabels(card, task) {
  const line = addText(card, "p", "");
  if (isFinished(task)) {
    addLabel(line, "Finished", "label-success");
  } else if (isOverdue(task)) {
    addLabel(line, "Overdue", "label-error");
  } else {
    addLabel(line, "To do", "");
  }

  if (hasTurnedIn(task, currentMember.id)) {
    addLabel(line, "You turned in work", "label-success");
  }
}

function addTaskDetails(card, task) {
  const lines = [
    task.due_date ? `Due ${formatDate(task.due_date)}` : "No due date",
    task.everyone_must_submit
      ? "Everyone must turn something in"
      : "Work from one person is enough",
    `People: ${task.roster.length}`,
  ];
  if (task.committees) {
    lines.push(`Committee: ${task.committees.name}`);
  }
  // The name is empty if the officer deleted their account.
  lines.push(`Made by ${task.added_by_name || "a former member"}`);

  const details = addText(card, "p", "");
  // append shows text the same safe way that textContent does.
  lines.forEach((line) => details.append(line, document.createElement("br")));
}

function addCardButtons(card, task) {
  const buttons = addText(card, "div", "");
  buttons.className = "button-row";
  if (isMine(task)) {
    addButton(buttons, "Turn in work", task.title, (button) => openWorkForm(task, button));
  }
  addButton(buttons, "People and work", task.title, () => openTask(task));
  if (canAssign()) {
    addButton(buttons, "Edit", task.title, (button) => openTaskForm(task, button));
    addButton(buttons, "Delete", task.title, (button) => askToDeleteTask(task, button));
  }
}

function makeTaskCard(task) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", task.title);
  addLabels(card, task);
  if (task.description) {
    // Keeps the new lines that the officer typed.
    addText(card, "p", task.description).style.whiteSpace = "pre-wrap";
  }
  addTaskDetails(card, task);
  addCardButtons(card, task);
  return card;
}

function showList(name, listTasks) {
  document.querySelector(`#${name}-list`).replaceChildren(...listTasks.map(makeTaskCard));
  document.querySelector(`#no-${name}`).hidden = listTasks.length > 0;
}

function showTasks() {
  const unfinished = tasks.filter((task) => !isFinished(task));
  showList("own", unfinished.filter(isMine));
  // Only officers and old officers get tasks that they are not on.
  showList("other", unfinished.filter((task) => !isMine(task)));
  showList("finished", tasks.filter(isFinished));
}
