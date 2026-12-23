// The pop-up form where an officer marks someone present, excused, or unexcused.

const markDialog = document.querySelector("#mark-dialog");
const markForm = document.querySelector("#mark-form");
const markMessage = document.querySelector("#mark-message");
const statusField = document.querySelector("#mark-status");

let personToMark = null;

function openMarkForm(person) {
  personToMark = person;
  resetForm(markForm, markMessage);
  document.querySelector("#mark-title").textContent = `Mark ${person.full_name}`;
  statusField.value = person.status || "Present";
  // There is nothing to clear until someone has been marked.
  document.querySelector("#mark-clear").disabled = !person.status;
  markDialog.showModal();
}

async function saveMark() {
  const person = personToMark;
  const { error } = await database.rpc("mark_attendance", {
    which_meeting: attendanceMeetingId,
    which_member: person.member_id,
    // The database clears the mark when it gets null.
    new_status: statusField.value || null,
  });
  if (error) {
    showMessage(markMessage, "error",
      "Error: this was not saved. They may have just checked in with the QR code. Check " +
      "the list and your internet, then try again.");
    return false;
  }

  markDialog.close();
  await loadAttendance();
  showMessage(attendanceMessage, "success", `Success: ${person.full_name} was updated.`);
  return false;
}

setUpForm(markForm, markMessage, saveMark);
setUpClosing(markDialog, document.querySelector("#mark-cancel"));

// openDialog in js/dialogs.js cannot do this, because the list loads again every few
// seconds and makes new buttons. The button is gone if they just checked in.
markDialog.addEventListener("close", function () {
  const button = document.getElementById(`mark-${personToMark.member_id}`);
  (button || attendanceTitle).focus();
});
