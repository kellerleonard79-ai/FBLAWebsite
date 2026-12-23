// Shows the candidates, with one card for each title.

// The label includes the name, because "Edit" alone does not tell a screen reader
// user which candidate it is for.
function addCandidateButton(parent, text, candidate, whenClicked) {
  const button = addText(parent, "button", text);
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.setAttribute("aria-label", `${text} ${candidate.name}`);
  button.addEventListener("click", () => whenClicked(candidate, button));
}

function addCandidate(list, candidate) {
  const item = addText(list, "li", "");
  addText(item, "span", candidate.name);

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  buttons.style.margin = "0.25rem 0 1rem";
  addCandidateButton(buttons, "Edit", candidate, openEditForm);
  addCandidateButton(buttons, "Remove", candidate, askToRemoveCandidate);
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
