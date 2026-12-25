// Asks before taking an SGA account off the list. js/delete-dialog.js has the pop-up.

function askToDeleteAccount(account, button) {
  openDeleteQuestion({
    title: "Delete this account?",
    name: account.name,
    warning: "This only removes it from this list. The real account stays open. You cannot " +
      "undo this.",
    action: () => deleteOneRow("sga_accounts", account.id),
    showChanges: () => showChanges("Success: the account was deleted from this list."),
  }, button);
}
