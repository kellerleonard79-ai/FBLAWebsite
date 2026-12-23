// Asks before deleting an archive item, then deletes it and its file.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

let itemToDelete = null;

function openDeleteQuestion(item, button) {
  itemToDelete = item;
  clearMessage(deleteMessage);
  document.querySelector("#delete-name").textContent = item.title;
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

function showDeleteError() {
  showMessage(deleteMessage, "error",
    "Error: this item was not deleted. Check your internet and try again. If it still does " +
    "not work, reload the page.");
}

async function deleteItem() {
  // Remember the item, in case another one is chosen before this finishes.
  const item = itemToDelete;

  // The file goes first. If the next step fails, the item is still in the list, so
  // the member can try again. The other way around, the file could be left behind.
  if (item.file_path) {
    const { error } = await database.storage.from("archives").remove([item.file_path]);
    if (error) {
      showDeleteError();
      return false;
    }
  }

  // "single" gives an error if no row was deleted.
  const { error } = await database
    .from("archive_items")
    .delete()
    .eq("id", item.id)
    .select("id")
    .single();
  if (error) {
    showDeleteError();
    return false;
  }

  deleteDialog.close();
  await showChanges("success", "Success: the item was deleted.");
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteItem);
document.querySelector("#delete-cancel").addEventListener("click", () => deleteDialog.close());
