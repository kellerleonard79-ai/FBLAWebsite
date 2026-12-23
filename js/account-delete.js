// Asks before taking an SGA account off the list, then deletes its row.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

let accountToDelete = null;

function openDeleteQuestion(account, button) {
  accountToDelete = account;
  clearMessage(deleteMessage);
  document.querySelector("#delete-name").textContent = account.name;
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

async function deleteAccount() {
  // "single" gives an error if no row was deleted.
  const { error } = await database
    .from("sga_accounts")
    .delete()
    .eq("id", accountToDelete.id)
    .select("id")
    .single();
  if (error) {
    showMessage(deleteMessage, "error",
      "Error: this account was not deleted. Check your internet and try again. If it still " +
      "does not work, reload the page.");
    return false;
  }

  deleteDialog.close();
  await showChanges("Success: the account was deleted from this list.");
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteAccount);
document.querySelector("#delete-cancel").addEventListener("click", () => deleteDialog.close());
