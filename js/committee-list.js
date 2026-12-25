// Shows each committee as a card.

function findChair(committee) {
  return committee.members.find((member) => member.is_chair);
}

function addRoster(card, committee) {
  if (committee.members.length === 0) {
    addText(card, "p", "Nobody is on this committee yet.");
    return;
  }

  const chair = findChair(committee);
  addText(card, "p", chair ? `Chair: ${chair.full_name}` : "Chair: none yet");
  addText(card, "p", `Members: ${committee.members.length}`);

  const list = document.createElement("ul");
  committee.members.forEach((member) => addText(list, "li", describePerson(member)));
  card.append(list);
}

function addManagerButtons(card, committee) {
  const buttons = addText(card, "div", "");
  buttons.className = "button-row";

  const membersButton = addButton(buttons, "Members", committee.name, () => openRoster(committee));
  // js/committee-roster.js uses this id to find the button again.
  membersButton.id = `members-${committee.id}`;
  addButton(buttons, "Edit", committee.name, (button) => openEditForm(committee, button));
  addButton(buttons, "Delete", committee.name, (button) => askToDeleteCommittee(committee, button));
}

function makeCard(committee) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", committee.name);
  if (committee.description) {
    addText(card, "p", committee.description);
  }
  addRoster(card, committee);
  if (canManage()) {
    addManagerButtons(card, committee);
  }
  return card;
}

function showCommittees() {
  document.querySelector("#committee-list").replaceChildren(...committees.map(makeCard));
  document.querySelector("#no-committees").hidden = committees.length > 0;
}
