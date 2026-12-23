// Saves the item in the pop-up form, and uploads its file.
// js/archive-form.js must load first, because it has the form and its fields.

// ---------- Reading the form ----------

// Splits text into a list, without extra spaces or empty parts.
function splitText(text, separator) {
  return text.split(separator).map((part) => part.trim()).filter((part) => part !== "");
}

function readDetails() {
  return {
    title: itemFields["item-title"].value.trim(),
    description: itemFields["item-description"].value.trim(),
    category: itemFields["item-category"].value.trim(),
    folder: splitText(itemFields["item-folder"].value, "/").join("/"),
    // Lowercase, so "Fall" and "fall" are the same tag.
    tags: [...new Set(splitText(itemFields["item-tags"].value.toLowerCase(), ","))],
    lowest_role: itemFields["item-lowest-role"].value,
  };
}

// ---------- Saving ----------

// The database requires a file to be in the folder of whoever added the item. An
// admin can edit someone else's item, so this is not always the current member.
function makeFilePath(file) {
  const folder = editedItem ? editedItem.added_by : currentMember.id;
  // Storage refuses some symbols and very long names. The random id keeps two
  // files with the same name apart.
  const safeName = file.name.replace(/[^\w.-]/g, "_").slice(-100);
  return `${folder}/${crypto.randomUUID()}-${safeName}`;
}

// "single" gives an error if no row was saved. Without it, a blocked update would
// look like it worked.
function saveRow(row) {
  const table = database.from("archive_items");
  const request = editedItem ? table.update(row).eq("id", editedItem.id) : table.insert(row);
  return request.select("id").single();
}

function showSaveError() {
  showMessage(itemMessage, "error",
    "Error: this item was not saved. Check your internet and try again. If it still does " +
    "not work, reload the page.");
}

async function saveItem() {
  const files = database.storage.from("archives");
  const row = readDetails();
  const newFile = itemFields["item-source"].value === "file" ? fileField.files[0] : null;

  if (newFile) {
    showMessage(itemMessage, "info", "Uploading the file. This may take a minute.");
    row.file_path = makeFilePath(newFile);
    row.link = null;
    const { error } = await files.upload(row.file_path, newFile);
    if (error) {
      showSaveError();
      return false;
    }
  } else if (itemFields["item-source"].value === "link") {
    row.file_path = null;
    row.link = linkField.value;
  }

  const { error } = await saveRow(row);
  if (error) {
    // Do not leave behind a file that no item uses.
    if (newFile) {
      await files.remove([row.file_path]);
    }
    showSaveError();
    return false;
  }

  // file_path is only in the row when the file or link changed.
  const oldPath = editedItem && editedItem.file_path;
  if (oldPath && "file_path" in row) {
    const { data, error: removeError } = await files.remove([oldPath]);
    if (removeError || data.length === 0) {
      itemDialog.close();
      await showChanges("error",
        "Error: the item was saved, but its old file is still in storage. Tell an admin.");
      return false;
    }
  }

  itemDialog.close();
  await showChanges("success", "Success: the item was saved.");
  return false;
}

setUpForm(itemForm, itemMessage, saveItem);
