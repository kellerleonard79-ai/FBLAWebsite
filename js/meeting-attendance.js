// Shows officers who is at one meeting, and if there are enough people to vote.
// js/meeting-check-in.js opens check-in, and js/meeting-mark.js marks people.

const attendanceSection = document.querySelector("#attendance-section");
const attendanceTitle = document.querySelector("#attendance-title");
const attendanceMessage = document.querySelector("#attendance-message");

// Also says that the attendance is loading.
const quorumText = document.querySelector("#quorum");

const attendanceErrorText =
  "Error: the attendance could not load. Check your internet and reload the page.";

// The id of the meeting whose attendance is showing, or null.
let attendanceMeetingId = null;
let roster = [];

// ---------- Showing the attendance ----------

function describeMethod(person) {
  if (person.method === "Officer") {
    // The name is empty if the officer deleted their account.
    return `Marked by ${person.marked_by_name || "a former member"}`;
  }
  return person.method || "";
}

function describeMarkTime(person) {
  if (!person.marked_at) {
    return "";
  }
  return new Date(person.marked_at).toLocaleString("en-US",
    { dateStyle: "medium", timeStyle: "short" });
}

function addMarkButton(cell, person) {
  // Nobody can change the row of someone who used the QR code.
  if (person.method !== "QR code") {
    const button = addButton(cell, "Mark", person.full_name, () => openMarkForm(person));
    // js/meeting-mark.js uses this id to find the button again.
    button.id = `mark-${person.member_id}`;
  }
}

// The Mark button comes early, so phones show it without scrolling sideways.
function makeRosterRow(person) {
  const row = document.createElement("tr");
  const name = addText(row, "th", person.full_name);
  name.scope = "row";
  // Lets long names wrap, so the table does not get very wide.
  name.style.whiteSpace = "normal";
  name.style.overflowWrap = "anywhere";
  name.style.minWidth = "7rem";
  // Wraps between words, but never in the middle of one.
  const status = addText(row, "td", person.status || "Not marked");
  status.style.whiteSpace = "normal";
  status.style.overflowWrap = "normal";

  // Old officers do not get this column, because they can only look.
  if (can("create_meetings")) {
    addMarkButton(addText(row, "td", ""), person);
  }

  addText(row, "td", describeMethod(person));
  addText(row, "td", describeMarkTime(person));
  return row;
}

function showRoster(newRoster) {
  // This runs every few seconds. Replacing rows that did not change would make
  // screen readers read them again.
  if (JSON.stringify(newRoster) === JSON.stringify(roster)) {
    return;
  }
  roster = newRoster;

  const rows = document.querySelector("#roster-rows");
  const focusedId = rows.contains(document.activeElement) ? document.activeElement.id : null;
  rows.replaceChildren(...roster.map(makeRosterRow));
  // The button that had keyboard focus was replaced, so focus the new one.
  if (focusedId) {
    (document.getElementById(focusedId) || attendanceTitle).focus();
  }
}

function showQuorum(quorum) {
  const rule = meetings.find((one) => one.id === attendanceMeetingId).quorum_rule;
  const people = rule === "Half of officers" ? "Officers present" : "Present";
  const result = quorum.present_count >= quorum.needed_count
    ? "There is a quorum."
    : "There is no quorum yet.";
  const text = `${people}: ${quorum.present_count}. Needed for a quorum: ` +
    `${quorum.needed_count}. ${result}`;

  // Setting the same text again could make screen readers repeat it.
  if (quorumText.textContent !== text) {
    quorumText.textContent = text;
  }
}

// ---------- Loading ----------

async function loadAttendance() {
  const meetingId = attendanceMeetingId;
  const meeting = { which_meeting: meetingId };
  const [people, quorum, code] = await Promise.all([
    database.rpc("meeting_roster", meeting),
    database.rpc("meeting_quorum", meeting).single(),
    database.rpc("open_code", meeting).maybeSingle(),
  ]);

  // Someone may have opened a different meeting while this one was loading.
  if (meetingId !== attendanceMeetingId) {
    return;
  }
  if (people.error || quorum.error || code.error) {
    // Showing the same message again would make screen readers repeat it.
    if (attendanceMessage.textContent !== attendanceErrorText) {
      showMessage(attendanceMessage, "error", attendanceErrorText);
      quorumText.textContent = "";
    }
    return;
  }

  if (attendanceMessage.textContent === attendanceErrorText) {
    clearMessage(attendanceMessage);
  }
  showRoster(people.data);
  showQuorum(quorum.data);
  showCheckIn(code.data);
  document.querySelector("#attendance-details").hidden = false;
}

// Runs when someone presses "Attendance" on a meeting's card.
async function openAttendance(meeting) {
  closeAgenda();
  attendanceMeetingId = meeting.id;
  clearMessage(attendanceMessage);
  document.querySelector("#attendance-details").hidden = true;
  quorumText.textContent = "Loading the attendance.";
  attendanceTitle.textContent = `Attendance: ${describeMeeting(meeting)}`;
  attendanceSection.hidden = false;
  // This is below the cards, so take everyone there.
  attendanceTitle.focus();
  await loadAttendance();
}

function closeAttendance() {
  attendanceMeetingId = null;
  attendanceSection.hidden = true;
  showCheckIn(null);
}

// The meeting may have a new name or quorum rule, or be gone, after a save or delete.
async function refreshAttendance() {
  if (!attendanceMeetingId) {
    return;
  }

  const meeting = meetings.find((one) => one.id === attendanceMeetingId);
  if (!meeting) {
    closeAttendance();
    return;
  }
  attendanceTitle.textContent = `Attendance: ${describeMeeting(meeting)}`;
  await loadAttendance();
}

// Shows people as they check in, and notices when the time runs out.
setInterval(function () {
  if (isCheckInOpen) {
    loadAttendance();
  }
}, 5000);
