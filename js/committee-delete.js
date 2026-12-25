// Asks before deleting a committee. js/delete-dialog.js has the pop-up.

function askToDeleteCommittee(committee, button) {
  openDeleteQuestion({
    title: "Delete this committee?",
    name: committee.name,
    // The database deletes the member list by itself.
    warning: "Its member list will be gone too. You cannot undo this.",
    action: () => deleteOneRow("committees", committee.id),
    showChanges: () => showChanges("Success: the committee was deleted."),
  }, button);
}
