// Asks before deleting an archive item and its file. js/delete-dialog.js has the pop-up.

function askToDeleteItem(item, button) {
  openDeleteQuestion({
    title: "Delete this item?",
    name: item.title,
    warning: "Its file or link will be gone for everyone. You cannot undo this.",
    action: () => deleteItem(item),
    showChanges: () => showChanges("success", "Success: the item was deleted."),
  }, button);
}

// The file goes first. If the next step fails, the item is still in the list, so the
// member can try again. The other way around, the file could be left behind.
async function deleteItem(item) {
  if (item.file_path) {
    const { error } = await database.storage.from("archives").remove([item.file_path]);
    if (error) {
      return deleteErrorText;
    }
  }
  return deleteOneRow("archive_items", item.id);
}
