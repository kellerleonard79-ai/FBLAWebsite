// Starts the meetings page: checks permission, loads the meetings, and shows
// changes after a save. The rest is in the other files that start with "meeting-".
//
// Members typed most of what this page shows, so these files only use
// textContent for it, never innerHTML. That way typed code cannot run.

const meetingsMessage = document.querySelector("#meetings-message");

// The other meeting files use these two.
let currentMember = null;
let meetings = [];

// The database checks this too. Here it only decides which buttons to show.
function can(permission) {
  return currentMember.permissions.includes(permission);
}

// Old officers still see attendance for 4 weeks after their term ends.
function canSeeAttendance() {
  return can("create_meetings") || findOldTerm(currentMember, "create_meetings") !== undefined;
}

async function loadMeetings() {
  const { data, error } = await database
    .from("meetings")
    .select("*, attended_count, attendance(status)")
    // Officers can read everyone's attendance, but the cards only show their own.
    .eq("attendance.member_id", currentMember.id)
    .order("meeting_date")
    .order("start_time");
  if (error) {
    showMessage(meetingsMessage, "error",
      "Error: the meetings could not load. Check your internet and reload the page.");
    return;
  }

  meetings = data;
  showMeetings();
}

// Loads the meetings again after one was saved or deleted.
async function showMeetingChanges(text) {
  showMessage(meetingsMessage, "success", text);
  await loadMeetings();
  await refreshAgenda();
  await refreshAttendance();
  // The button that was pressed is gone, so move keyboard focus to the list.
  document.querySelector("#meetings-title").focus();
}

async function startMeetings() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  if (!can("view_meetings")) {
    showOnly(`<h1 class="page-title">Meetings</h1>
      <p role="status">Your role cannot see the meetings.</p>`);
    return;
  }

  const oldTerm = findOldTerm(currentMember, "create_meetings");
  if (oldTerm) {
    showOldAccess(oldTerm, "the attendance records");
  }

  document.querySelector("#add-meeting").hidden = !can("create_meetings");
  document.querySelector("#check-in-card").hidden = !can("create_meetings");
  document.querySelector("#change-heading").hidden = !can("create_meetings");
  document.querySelector("#add-agenda-item").hidden = !can("edit_agendas");
  await loadMeetings();
}

startMeetings();
