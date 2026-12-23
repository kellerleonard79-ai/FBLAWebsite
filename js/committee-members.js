// Saves the changes made in the members pop-up: adding and removing members, and
// choosing the chair. js/committee-roster.js must load first.

// True during a save. Until it ends, other buttons do nothing and the pop-up stays
// open, so two changes cannot get mixed up.
let isChanging = false;

// "sendChange" is a function that sends one change to the database.
async function changeRoster(sendChange, successText) {
  if (isChanging) {
    return;
  }
  isChanging = true;
  await sendAndShow(sendChange, successText);
  isChanging = false;
}

async function sendAndShow(sendChange, successText) {
  clearMessage(rosterMessage);
  const { error } = await sendChange();
  if (error) {
    showMessage(rosterMessage, "error",
      "Error: this change was not saved. Check your internet and try again. If it still " +
      "does not work, reload the page.");
    return;
  }

  const isLoaded = await loadCommittees();
  // The committee is missing if someone else just deleted it.
  if (!isLoaded || !findOpenCommittee()) {
    showMessage(rosterMessage, "error",
      "Error: the change was saved, but the new list could not load. Reload the page.");
    return;
  }

  showRoster();
  showMessage(rosterMessage, "success", successText);
  // The button that was pressed is gone, so move keyboard focus to the title.
  rosterTitle.focus();
}

// ---------- The changes ----------

// In each request, "single" gives an error if no row changed. Without it, a
// blocked change would look like it worked.

// The database keeps one chair for each committee, so this replaces the old one.
// Null means no chair.
function saveChair(memberId) {
  return database
    .from("committees")
    .update({ chair_id: memberId })
    .eq("id", openCommitteeId)
    .select("id")
    .single();
}

function makeChair(member) {
  changeRoster(() => saveChair(member.member_id),
    `Success: ${member.full_name} is now the chair.`);
}

function removeChair(member) {
  changeRoster(() => saveChair(null),
    `Success: ${member.full_name} is no longer the chair.`);
}

function removeMember(member) {
  const sendChange = () => database
    .from("committee_members")
    .delete()
    .eq("committee_id", openCommitteeId)
    .eq("member_id", member.member_id)
    .select("member_id")
    .single();
  changeRoster(sendChange, `Success: ${member.full_name} was removed.`);
}

async function addMember() {
  const member = activeMembers.find((person) => person.member_id === memberField.value);
  const sendChange = () => database
    .from("committee_members")
    .insert({ committee_id: openCommitteeId, member_id: member.member_id })
    .select("member_id")
    .single();
  await changeRoster(sendChange, `Success: ${member.full_name} was added.`);
  return false;
}

// ---------- Setup ----------

setUpForm(document.querySelector("#roster-form"), rosterMessage, addMember);

document.querySelector("#roster-close").addEventListener("click", function () {
  if (!isChanging) {
    rosterDialog.close();
  }
});

// The browser sends "cancel" when someone presses Escape.
rosterDialog.addEventListener("cancel", function (event) {
  if (isChanging) {
    event.preventDefault();
  }
});
