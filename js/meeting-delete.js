// Asks before deleting a meeting or an agenda item. js/delete-dialog.js has the pop-up.

function askToDeleteMeeting(meeting, button) {
  openDeleteQuestion({
    title: "Delete this meeting?",
    name: describeMeeting(meeting),
    warning: "This also deletes its agenda and everyone's attendance. You cannot undo this.",
    action: () => deleteOneRow("meetings", meeting.id),
    showChanges: () => showMeetingChanges("Success: the meeting was deleted."),
  }, button);
}

function askToDeleteAgendaItem(item, button) {
  openDeleteQuestion({
    title: "Delete this agenda item?",
    name: item.content,
    warning: "This also deletes its notes. You cannot undo this.",
    action: () => deleteOneRow("agenda_items", item.id),
    showChanges: () => showAgendaChanges("Success: the agenda item was deleted."),
  }, button);
}
