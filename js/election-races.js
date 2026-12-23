// Shows a card for each race, and the pop-up form that adds or edits a race.
// js/election-candidates.js adds the candidates to each card.

const raceDialog = document.querySelector("#race-dialog");
const raceForm = document.querySelector("#race-form");
const raceFormMessage = document.querySelector("#race-form-message");
const positionField = document.querySelector("#race-position");
const gradeField = document.querySelector("#race-grade");

// The race being edited. It is null while adding a new one.
let editedRace = null;

// ---------- Showing the races ----------

function describeVoters(race) {
  return race.voting_grade ? `Grade ${race.voting_grade} votes` : "Everyone votes";
}

function addRaceButtons(card, race) {
  const buttons = addText(card, "div", "");
  buttons.className = "button-row";
  buttons.style.marginBottom = "1rem";
  addButton(buttons, "Edit race", race.position, (button) => openRaceForm(race, button));
  addButton(buttons, "Delete race", race.position, (button) => askToDeleteRace(race, button));
}

function makeRaceCard(race) {
  const card = document.createElement("article");
  card.className = "card";
  card.style.marginBottom = "1rem";
  addText(card, "h3", race.position);
  addText(card, "p", describeVoters(race));

  if (isRunningIn(race)) {
    addText(card, "p", "You are running in this race, so another admin must review, score, " +
      "and count it.");
  } else if (isBeforeVoting()) {
    addRaceButtons(card, race);
  }
  addCandidates(card, race);
  return card;
}

function showRaces() {
  document.querySelector("#no-races").hidden = races.length > 0;
  document.querySelector("#add-race").hidden = !isBeforeVoting();
  document.querySelector("#race-list").replaceChildren(...races.map(makeRaceCard));
}

function askToDeleteRace(race, button) {
  askFirst({
    title: "Delete this race?",
    text: `${race.position}. You can only delete a race that nobody has applied for.`,
    buttonText: "Delete race",
    action: () => deleteRow("races", race.id),
    successText: "Success: the race was deleted.",
    part: "races",
  }, button);
}

// ---------- The form ----------

// Gives the positions that are not in this election yet.
async function loadPositions() {
  const { data, error } = await database
    .from("positions").select("title").order("group_name").order("sort_order");
  if (error) {
    showMessage(raceFormMessage, "error",
      "Error: the positions could not load. Check your internet and reload the page.");
    return [];
  }
  return data
    .map((position) => position.title)
    .filter((title) => !races.some((race) => race.position === title));
}

// People have already applied for a race's position, so only who votes can change.
async function prepareRaceForm(race) {
  editedRace = race;
  resetForm(raceForm, raceFormMessage);
  document.querySelector("#race-dialog-title").textContent = race ? "Edit race" : "Add a race";
  positionField.replaceChildren(new Option("Choose one", ""));
  positionField.disabled = race !== null;

  if (race) {
    positionField.add(new Option(race.position, race.position));
    positionField.value = race.position;
    gradeField.value = race.voting_grade || "everyone";
    return;
  }
  const titles = await loadPositions();
  titles.forEach((title) => positionField.add(new Option(title, title)));
}

function openRaceForm(race, button) {
  prepareRaceForm(race);
  button.dataset.opens = "race-dialog";
  openDialog(button);
}

async function saveRace() {
  const table = database.from("races");
  // The database saves "everyone" as an empty grade.
  const grade = gradeField.value === "everyone" ? null : gradeField.value;
  const request = editedRace
    ? table.update({ voting_grade: grade }).eq("id", editedRace.id)
    : table.insert({
      election_id: shownElection.id, position: positionField.value, voting_grade: grade,
    });
  const { error } = await request.select("id").single();
  if (error) {
    showMessage(raceFormMessage, "error", describeError(error));
    return false;
  }

  raceDialog.close();
  await showChanges("Success: the race was saved.", "races");
  return false;
}

setUpForm(raceForm, raceFormMessage, saveRace);
setUpClosing(raceDialog, document.querySelector("#race-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-race-button").addEventListener("click", () => prepareRaceForm(null));
