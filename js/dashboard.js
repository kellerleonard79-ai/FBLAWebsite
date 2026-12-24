// Shows a new officer's handoff, the next meeting, tasks, committees, dues, and calendar
// on the dashboard.
//
// Members typed some of what this page shows, so this file only uses textContent
// for it, never innerHTML. That way typed code cannot run.

// js/assignment-list.js and js/handoff-helpers.js use this too.
let currentMember = null;

// The database checks this too. Here it only decides which cards to show.
function can(permission) {
  return currentMember.permissions.includes(permission);
}

function showLoadError(box, name) {
  showMessage(box, "error",
    `Error: your ${name} could not load. Check your internet and reload the page.`);
}

// ---------- Handoff ----------

// The card goes away after the last step. The page itself stays in the menu.
async function showHandoff() {
  const { data, error } = await loadHandoffs();
  if (error) {
    document.querySelector("#handoff-card").hidden = false;
    showLoadError(document.querySelector("#handoff-message"), "handoff");
    return;
  }

  const handoff = findOwnHandoff(data);
  if (handoff && handoff.steps_done < handoff.steps_total) {
    document.querySelector("#handoff-card").hidden = false;
    document.querySelector("#handoff-steps").textContent =
      `You are the new ${handoff.officer_position}. ` +
      describeSteps(handoff.steps_total, handoff.steps_done);
  }
}

// ---------- Next meeting ----------

// A meeting with no end time stays on the dashboard for the whole day.
function hasEnded(meeting) {
  if (meeting.meeting_date > getToday() || !meeting.end_time) {
    return false;
  }
  return new Date(`${meeting.meeting_date}T${meeting.end_time}`) < new Date();
}

async function showNextMeeting() {
  document.querySelector("#meeting-card").hidden = false;

  const { data, error } = await database
    .from("meetings")
    .select("title, meeting_date, start_time, end_time")
    .gte("meeting_date", getToday())
    .order("meeting_date")
    .order("start_time");
  if (error) {
    showLoadError(document.querySelector("#meeting-message"), "next meeting");
    return;
  }

  const meeting = data.find((row) => !hasEnded(row));
  if (!meeting) {
    document.querySelector("#no-meeting").hidden = false;
    return;
  }

  const box = document.querySelector("#next-meeting");
  addText(box, "h3", meeting.title);
  addText(box, "p", formatDate(meeting.meeting_date));
  addText(box, "p", describeTimes(meeting));
}

// ---------- Tasks ----------

async function showOwnTasks() {
  const { data, error } = await database
    .from("tasks")
    .select("title, due_date, everyone_must_submit, roster, task_submissions(member_id)")
    // The soonest is first, and tasks with no due date go last.
    .order("due_date", { nullsFirst: false })
    .order("added_at");
  if (error) {
    showLoadError(document.querySelector("#tasks-message"), "tasks");
    return;
  }

  // The database sends officers every task, so leave out the ones they are not on.
  const ownTasks = data.filter(needsMyWork);
  document.querySelector("#no-tasks").hidden = ownTasks.length > 0;
  ownTasks.forEach((task) => addTaskLine(document.querySelector("#task-list"), task));
}

// ---------- Committees ----------

async function showOwnCommittees() {
  document.querySelector("#committees-card").hidden = false;

  // The rosters have only the id of each committee, so load the names too.
  const [names, rosters] = await Promise.all([
    database.from("committees").select("id, name").order("name"),
    database.rpc("committee_rosters"),
  ]);
  if (names.error || rosters.error) {
    showLoadError(document.querySelector("#committees-message"), "committees");
    return;
  }

  const ownRows = rosters.data.filter((row) => row.member_id === currentMember.id);
  document.querySelector("#no-committees").hidden = ownRows.length > 0;

  names.data.forEach(function (committee) {
    const ownRow = ownRows.find((row) => row.committee_id === committee.id);
    if (ownRow) {
      const item = addText(document.querySelector("#committee-list"), "li", `${committee.name} `);
      if (ownRow.is_chair) {
        addLabel(item, "Chair", "label-main");
      }
    }
  });
}

// ---------- Dues ----------

function showDues() {
  document.querySelector("#dues-card").hidden = false;

  const line = document.querySelector("#dues");
  if (currentMember.dues_paid) {
    addLabel(line, "Paid", "label-success");
  } else {
    addLabel(line, "Not paid", "label-error");
  }
}

// ---------- Starting ----------

async function startDashboard() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  // Each card loads by itself, so one problem does not stop the others.
  if (currentMember.hasHandoff) {
    showHandoff();
  }
  if (can("view_meetings")) {
    showNextMeeting();
  }
  // Rosters are lists of names, so they need the member directory's permission.
  if (can("view_directory")) {
    showOwnCommittees();
  }
  // The adviser is not a student, so they do not pay dues.
  if (!currentMember.is_adviser) {
    showDues();
  }
  // Every approved member can use these two.
  showOwnTasks();
  showCalendar();
}

startDashboard();
