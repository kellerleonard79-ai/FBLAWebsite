// Shows each meeting as a card, with upcoming meetings apart from past ones.

function describeTimes(meeting) {
  const start = formatTime(meeting.start_time);
  return meeting.end_time ? `${start} to ${formatTime(meeting.end_time)}` : start;
}

// Two meetings can have the same title, so buttons also say the date.
function describeMeeting(meeting) {
  return `${meeting.title}, ${formatDate(meeting.meeting_date)}`;
}

function isUpcoming(meeting) {
  return meeting.meeting_date >= getToday();
}

function addOwnAttendance(card, meeting) {
  const ownRow = meeting.attendance[0];
  // Before the meeting, there is nothing to say yet.
  if (ownRow || !isUpcoming(meeting)) {
    addText(card, "p", `Your attendance: ${ownRow ? ownRow.status : "Not marked"}`);
  }
}

function addMeetingDetails(card, meeting) {
  const lines = [formatDate(meeting.meeting_date), describeTimes(meeting)];
  if (meeting.led_by) {
    lines.push(`Led by ${meeting.led_by}`);
  }
  if (meeting.next_meeting_date) {
    lines.push(`Next meeting: ${formatDate(meeting.next_meeting_date)}`);
  }
  // The database counts, and sends nothing to members who may not see it.
  if (meeting.attended_count !== null) {
    lines.push(`Attended: ${meeting.attended_count}`);
  }

  const details = addText(card, "p", "");
  // append shows text the same safe way that textContent does.
  lines.forEach((line) => details.append(line, document.createElement("br")));
}

function makeMeetingCard(meeting) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", meeting.title);
  addMeetingDetails(card, meeting);
  if (meeting.summary) {
    // Keeps the new lines that the officer typed.
    addText(card, "p", meeting.summary).style.whiteSpace = "pre-wrap";
  }
  addOwnAttendance(card, meeting);

  const name = describeMeeting(meeting);
  const buttons = document.createElement("div");
  buttons.className = "button-row";
  addButton(buttons, "Agenda", name, () => openAgenda(meeting));
  if (canSeeAttendance()) {
    addButton(buttons, "Attendance", name, () => openAttendance(meeting));
  }
  if (can("create_meetings")) {
    addButton(buttons, "Edit", name, (button) => openMeetingForm(meeting, button));
    addButton(buttons, "Delete", name, (button) => askToDeleteMeeting(meeting, button));
  }
  card.append(buttons);
  return card;
}

function showMeetings() {
  // The database sends the oldest first. Past meetings show the newest first.
  const upcoming = meetings.filter(isUpcoming);
  const past = meetings.filter((meeting) => !isUpcoming(meeting)).reverse();

  document.querySelector("#upcoming-list").replaceChildren(...upcoming.map(makeMeetingCard));
  document.querySelector("#past-list").replaceChildren(...past.map(makeMeetingCard));
  document.querySelector("#no-upcoming").hidden = upcoming.length > 0;
  document.querySelector("#no-past").hidden = past.length > 0;
}
