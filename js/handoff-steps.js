// Lists the steps of one handoff, and lets the new officer mark them done.
// js/handoff-step-details.js fills in what each step shows.

const stepsMessage = document.querySelector("#steps-message");

// ---------- Loading the steps ----------

// "name" is what the database calls the step. Every SGA account is its own step.
function listSteps(accounts) {
  return [
    { name: "Last officer", title: "Meet the last officer", account: null },
    { name: "Job guide", title: "Read the job guide", account: null },
    { name: "Archive items", title: "Look at the last officer's archive items", account: null },
    { name: "Unfinished tasks", title: "Check the tasks that moved to you", account: null },
    ...accounts.map((account) =>
      ({ name: "SGA account", title: `Get into ${account.name}`, account })),
  ];
}

// A step is done if the database has a row for it. The step keeps the row's id, because
// undoing the step deletes that row.
function addDoneIds(steps, doneRows) {
  steps.forEach(function (step) {
    const accountId = step.account ? step.account.id : null;
    const doneRow = doneRows.find((row) =>
      row.step === step.name && row.account_id === accountId);
    step.doneId = doneRow ? doneRow.id : null;
  });
}

// Returns null if the steps could not load.
async function loadSteps(handoff) {
  const [accounts, doneRows] = await Promise.all([
    database.from("sga_accounts").select("*")
      .eq("position", handoff.officer_position).order("name"),
    database.from("handoff_steps").select("*").eq("handoff_id", handoff.id),
  ]);
  if (accounts.error || doneRows.error) {
    return null;
  }

  const steps = listSteps(accounts.data);
  addDoneIds(steps, doneRows.data);
  return steps;
}

// ---------- Marking a step ----------

// Both of these return the database's answer. "single" gives an error if nothing was
// changed. Without it, a blocked change would look like it worked.
function markDone(handoff, step) {
  return database.from("handoff_steps")
    .insert({
      handoff_id: handoff.id,
      step: step.name,
      account_id: step.account ? step.account.id : null,
    })
    .select("id").single();
}

function undoStep(step) {
  return database.from("handoff_steps").delete().eq("id", step.doneId).select("id").single();
}

function showStepsLeft(steps) {
  const doneCount = steps.filter((step) => step.doneId).length;
  document.querySelector("#steps-left").textContent = describeSteps(steps.length, doneCount);
}

async function saveStep(checkbox, handoff, steps, step) {
  clearMessage(stepsMessage);
  // Stops a second press while the first one is still saving.
  checkbox.disabled = true;
  const { data, error } = checkbox.checked
    ? await markDone(handoff, step)
    : await undoStep(step);
  checkbox.disabled = false;

  if (error) {
    checkbox.checked = !checkbox.checked;
    // js/meeting-helpers.js has saveErrorText.
    showMessage(stepsMessage, "error", saveErrorText);
  } else {
    step.doneId = checkbox.checked ? data.id : null;
    showStepsLeft(steps);
  }

  // Turning the box off drops keyboard focus, so put it back. Skip this if they already
  // moved on to something else.
  if (document.activeElement === document.body) {
    checkbox.focus();
  }
}

// ---------- Showing the steps ----------

function addDoneBox(card, handoff, steps, step) {
  const field = addText(card, "div", "");
  field.className = "field";
  const label = addText(field, "label", "");
  label.className = "choice";

  const checkbox = addText(label, "input", "");
  checkbox.type = "checkbox";
  checkbox.checked = step.doneId !== null;
  // "Done" alone does not tell a screen reader user which step it is for.
  checkbox.setAttribute("aria-label", `Done: ${step.title}`);
  checkbox.addEventListener("change", () => saveStep(checkbox, handoff, steps, step));
  label.append("Done");
}

function makeStepCard(handoff, steps, step) {
  const card = document.createElement("section");
  card.className = "card";
  card.style.marginBottom = "1.5rem";
  addText(card, "h3", step.title);
  addStepDetails(addText(card, "div", ""), handoff, step);
  addDoneBox(card, handoff, steps, step);
  return card;
}

async function showNewOfficer(handoff) {
  const steps = await loadSteps(handoff);
  if (!steps) {
    showLoadError();
    return;
  }

  document.querySelector("#new-officer-title").textContent =
    `Your first steps as ${handoff.officer_position}`;
  showStepsLeft(steps);
  document.querySelector("#step-list").replaceChildren(
    ...steps.map((step) => makeStepCard(handoff, steps, step)));
}
