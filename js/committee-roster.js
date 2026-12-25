// The pop-up that shows who is on one committee, with buttons to change it.
// js/committee-members.js saves the changes.

const rosterDialog = document.querySelector("#roster-dialog");
const rosterTitle = document.querySelector("#roster-title");
const rosterMessage = document.querySelector("#roster-message");
const memberField = document.querySelector("#new-member");

let openCommitteeId = null;

// Every load makes a new list, so this finds the open committee in the newest one.
function findOpenCommittee() {
  return committees.find((committee) => committee.id === openCommitteeId);
}

function showMemberChoices(committee) {
  const memberIds = committee.members.map((member) => member.member_id);
  const choices = activeMembers.filter((member) => !memberIds.includes(member.member_id));

  // Removes every choice except the first one, which is "Choose a member".
  memberField.length = 1;
  choices.forEach((member) =>
    memberField.add(new Option(describePerson(member), member.member_id)));
}

function addChairButton(parent, member) {
  if (member.is_chair) {
    addButton(parent, "Remove as chair", member.full_name, () => removeChair(member));
  } else {
    addButton(parent, "Make chair", member.full_name, () => makeChair(member));
  }
}

function makeRosterRow(member) {
  const row = document.createElement("li");
  const joined = new Date(member.joined_at).toLocaleDateString("en-US", { dateStyle: "medium" });
  addText(row, "p", `${describePerson(member)}. Joined ${joined}.`);

  const buttons = addText(row, "div", "");
  buttons.className = "button-row";
  addChairButton(buttons, member);
  addButton(buttons, "Remove", member.full_name, () => removeMember(member));
  return row;
}

function showRoster() {
  const committee = findOpenCommittee();
  const chair = findChair(committee);
  rosterTitle.textContent = `Members of ${committee.name}`;
  document.querySelector("#roster-chair").textContent =
    chair ? `Chair: ${chair.full_name}` : "Chair: none yet";
  document.querySelector("#roster-list").replaceChildren(...committee.members.map(makeRosterRow));
  showMemberChoices(committee);
}

function openRoster(committee) {
  openCommitteeId = committee.id;
  clearMessage(rosterMessage);
  // Clear the error left from the last time the pop-up was open.
  memberField.removeAttribute("aria-invalid");
  document.querySelector("#new-member-error").textContent = "";
  showRoster();
  rosterDialog.showModal();
}

// openDialog in js/dialogs.js cannot do this, because each change makes new cards,
// and the button that opened the pop-up is gone.
rosterDialog.addEventListener("close", function () {
  const openButton = document.getElementById(`members-${openCommitteeId}`);
  // The card is gone if someone else just deleted this committee.
  const nextFocus = openButton || document.querySelector("#committees-title");
  nextFocus.focus();
});
