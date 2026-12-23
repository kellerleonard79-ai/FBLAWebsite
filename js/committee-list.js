// Shows each committee as a card.

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
}

// Such as "Casey Class, Junior Class President, grade 11". Many members have no
// position, and the adviser has no grade.
function describeMember(member) {
  const parts = [member.full_name];
  if (member.member_position) {
    parts.push(member.member_position);
  }
  if (member.grade) {
    parts.push(`grade ${member.grade}`);
  }
  return parts.join(", ");
}

function findChair(committee) {
  return committee.members.find((member) => member.is_chair);
}

// The label includes a name, because "Edit" alone does not tell a screen reader
// user which committee or member it is for.
function makeButton(text, name) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.textContent = text;
  button.setAttribute("aria-label", `${text}: ${name}`);
  return button;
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
  committee.members.forEach((member) => addText(list, "li", describeMember(member)));
  card.append(list);
}

function makeManagerButtons(committee) {
  const membersButton = makeButton("Members", committee.name);
  // js/committee-roster.js uses this id to find the button again.
  membersButton.id = `members-${committee.id}`;
  membersButton.addEventListener("click", () => openRoster(committee));

  const editButton = makeButton("Edit", committee.name);
  editButton.addEventListener("click", () => openEditForm(committee, editButton));

  const deleteButton = makeButton("Delete", committee.name);
  deleteButton.addEventListener("click", () => openDeleteQuestion(committee, deleteButton));

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  buttons.append(membersButton, editButton, deleteButton);
  return buttons;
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
    card.append(makeManagerButtons(committee));
  }
  return card;
}

function showCommittees() {
  document.querySelector("#committee-list").replaceChildren(...committees.map(makeCard));
  document.querySelector("#no-committees").hidden = committees.length > 0;
}
