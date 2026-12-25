// Shows the candidates, with one card for each title.

function addCandidate(list, candidate) {
  const item = addText(list, "li", "");
  addText(item, "span", candidate.name);

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  buttons.style.margin = "0.25rem 0 1rem";
  addButton(buttons, "Edit", candidate.name, (button) => openEditForm(candidate, button));
  addButton(buttons, "Remove", candidate.name, (button) => askToRemoveCandidate(candidate, button));
  item.append(buttons);
}

function makeTitleCard(title) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", `Grade ${title.grade}: ${title.title}`);

  const names = candidates.filter((candidate) => candidate.title === title.title);
  if (names.length === 0) {
    addText(card, "p", "No candidates yet.");
    return card;
  }

  const list = document.createElement("ol");
  names.forEach((candidate) => addCandidate(list, candidate));
  card.append(list);
  return card;
}

function showCandidates() {
  document.querySelector("#candidate-lists").replaceChildren(...titles.map(makeTitleCard));
}

// js/confirm-dialog.js asks first, then calls showChanges in js/homecoming-court.js.
function askToRemoveCandidate(candidate, button) {
  askFirst({
    title: "Remove this candidate?",
    text: `${candidate.name} will no longer be on the ${candidate.title} list. Votes already ` +
      "cast for them stay in the results.",
    buttonText: "Remove candidate",
    action: () => deleteRow("court_candidates", candidate.id),
    successText: "Success: the candidate was removed.",
    part: "candidates-title",
  }, button);
}
