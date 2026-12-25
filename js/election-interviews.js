// Shows the interview times, and the pop-up form that adds one.

const timeDialog = document.querySelector("#time-dialog");
const timeForm = document.querySelector("#time-form");
const timeFormMessage = document.querySelector("#time-form-message");
const timeFields = timeForm.elements;

// ---------- Showing the times ----------

function makeTimeRow(time) {
  const row = document.createElement("tr");
  const heading = addText(row, "th", describeInterview(time));
  heading.scope = "row";
  // Lets the time wrap between words, but not in the middle of one.
  heading.style.whiteSpace = "normal";
  heading.style.overflowWrap = "normal";

  const name = addText(row, "td", time.candidates ? time.candidates.members.full_name : "Open");
  // Lets long names wrap, so the table does not get very wide.
  name.style.whiteSpace = "normal";
  name.style.overflowWrap = "anywhere";
  addButton(addText(row, "td", ""), "Delete", describeInterview(time),
    (button) => askToDeleteTime(time, button));
  return row;
}

function showInterviewTimes(times) {
  document.querySelector("#no-times").hidden = times.length > 0;
  document.querySelector("#times-table").hidden = times.length === 0;
  document.querySelector("#time-rows").replaceChildren(...times.map(makeTimeRow));
}

function askToDeleteTime(time, button) {
  const warning = time.candidates
    ? ` ${time.candidates.members.full_name} booked it, so tell them to choose another one.`
    : "";
  askFirst({
    title: "Delete this interview time?",
    text: `${describeInterview(time)}.${warning}`,
    buttonText: "Delete",
    action: () => deleteRow("interview_times", time.id),
    successText: "Success: the interview time was deleted.",
    part: "times",
  }, button);
}

// ---------- The form ----------

function checkInterviewEnd() {
  const start = timeFields["time-start"].value;
  const end = timeFields["time-end"].value;
  // Any text here makes the browser count the field as wrong.
  timeFields["time-end"].setCustomValidity(end && end <= start ? "too early" : "");
}

async function saveTime() {
  const row = {
    election_id: shownElection.id,
    interview_date: timeFields["time-date"].value,
    start_time: timeFields["time-start"].value,
    end_time: timeFields["time-end"].value,
  };
  const { error } = await saveRow("interview_times", row, null);
  // 23505 is the database's code for a value that must be unique but is not.
  if (error) {
    showMessage(timeFormMessage, "error", error.code === "23505"
      ? "Error: an interview already starts at this time."
      : describeError(error));
    return false;
  }

  timeDialog.close();
  await showChanges("Success: the interview time was added.", "times");
  return false;
}

timeFields["time-start"].addEventListener("change", checkInterviewEnd);
timeFields["time-end"].addEventListener("change", checkInterviewEnd);
setUpForm(timeForm, timeFormMessage, saveTime);
setUpClosing(timeDialog, document.querySelector("#time-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-time-button").addEventListener("click", function () {
  resetForm(timeForm, timeFormMessage);
  checkInterviewEnd();
});
