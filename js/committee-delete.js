// Asks before deleting a committee, then deletes it and its member list.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

let committeeToDelete = null;

function openDeleteQuestion(committee, button) {
  committeeToDelete = committee;
  clearMessage(deleteMessage);
  document.querySelector("#delete-name").textContent = committee.name;
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

async function deleteCommittee() {
  // The database deletes the member list by itself. "single" gives an error if no
  // committee was deleted.
  const { error } = await database
    .from("committees")
    .delete()
    .eq("id", committeeToDelete.id)
    .select("id")
    .single();
  if (error) {
    showMessage(deleteMessage, "error",
      "Error: this committee was not deleted. Check your internet and try again. If it " +
      "still does not work, reload the page.");
    return false;
  }

  deleteDialog.close();
  await showChanges("Success: the committee was deleted.");
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteCommittee);
document.querySelector("#delete-cancel").addEventListener("click", () => deleteDialog.close());
