// The pop-up form that adds or edits a meeting.

const meetingDialog = document.querySelector("#meeting-dialog");
const meetingForm = document.querySelector("#meeting-form");
const meetingMessage = document.querySelector("#meeting-message");
const meetingFields = meetingForm.elements;

// The meeting being edited. It is null while adding a new one.
let editedMeeting = null;

// ---------- Checking the fields ----------

function checkEndTime() {
  const start = meetingFields["meeting-start"].value;
  const end = meetingFields["meeting-end"].value;
  // Any text here makes the browser count the field as wrong.
  meetingFields["meeting-end"].setCustomValidity(end && end <= start ? "too early" : "");
}

// Only one quorum choice needs a number. Turning the field off also stops
// js/forms.js from checking it.
function showQuorumNumber() {
  const needsNumber = meetingFields["meeting-quorum"].value === "A set number";
  document.querySelector("#quorum-number-field").hidden = !needsNumber;
  meetingFields["meeting-quorum-number"].disabled = !needsNumber;
}

// ---------- Opening the form ----------

function fillMeetingForm(meeting) {
  meetingFields["meeting-title"].value = meeting.title;
  meetingFields["meeting-date"].value = meeting.meeting_date;
  // The database adds seconds to times. These fields do not need them.
  meetingFields["meeting-start"].value = meeting.start_time.slice(0, 5);
  meetingFields["meeting-end"].value = (meeting.end_time || "").slice(0, 5);
  meetingFields["meeting-leader"].value = meeting.led_by;
  meetingFields["meeting-summary"].value = meeting.summary;
  meetingFields["meeting-next"].value = meeting.next_meeting_date || "";
  meetingFields["meeting-quorum"].value = meeting.quorum_rule;
  meetingFields["meeting-quorum-number"].value = meeting.quorum_number || "";
}

function prepareMeetingForm(meeting) {
  editedMeeting = meeting;
  resetForm(meetingForm, meetingMessage);
  document.querySelector("#meeting-dialog-title").textContent =
    meeting ? "Edit meeting" : "Add a meeting";
  if (meeting) {
    fillMeetingForm(meeting);
  }
  checkEndTime();
  showQuorumNumber();
}

function openMeetingForm(meeting, button) {
  prepareMeetingForm(meeting);
  button.dataset.opens = "meeting-dialog";
  openDialog(button);
}

// ---------- Saving ----------

// The database needs null, not empty text, for a date, time, or number that was
// left out.
function readMeetingForm() {
  const rule = meetingFields["meeting-quorum"].value;
  return {
    title: meetingFields["meeting-title"].value.trim(),
    meeting_date: meetingFields["meeting-date"].value,
    start_time: meetingFields["meeting-start"].value,
    end_time: meetingFields["meeting-end"].value || null,
    led_by: meetingFields["meeting-leader"].value.trim(),
    summary: meetingFields["meeting-summary"].value.trim(),
    next_meeting_date: meetingFields["meeting-next"].value || null,
    quorum_rule: rule,
    quorum_number: rule === "A set number" ? meetingFields["meeting-quorum-number"].value : null,
  };
}

async function saveMeeting() {
  const { error } = await saveRow("meetings", readMeetingForm(), editedMeeting);
  if (error) {
    showMessage(meetingMessage, "error", saveErrorText);
    return false;
  }

  meetingDialog.close();
  await showMeetingChanges("Success: the meeting was saved.");
  return false;
}

// ---------- Setup ----------

meetingFields["meeting-start"].addEventListener("change", checkEndTime);
meetingFields["meeting-end"].addEventListener("change", checkEndTime);
meetingFields["meeting-quorum"].addEventListener("change", showQuorumNumber);
setUpForm(meetingForm, meetingMessage, saveMeeting);
setUpClosing(meetingDialog, document.querySelector("#meeting-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-meeting-button")
  .addEventListener("click", () => prepareMeetingForm(null));
