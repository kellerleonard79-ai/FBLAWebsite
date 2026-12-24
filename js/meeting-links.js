// Shows the archive items that are linked to an agenda item, and opens them.
// js/meeting-links-form.js adds and removes them. The Officer Handoff page uses
// addOpenButton too.
//
// The database only sends the items that this member's role can open.

// The link works for 60 seconds, which is only meant to be enough to open it.
async function openArchiveFile(archiveItem, messageBox) {
  clearMessage(messageBox);
  const { data, error } = await database.storage
    .from("archives")
    .createSignedUrl(archiveItem.file_path, 60);
  if (error) {
    showMessage(messageBox, "error",
      `Error: "${archiveItem.title}" could not open. Check your internet, reload the page, ` +
      "and try again.");
    return;
  }
  location.assign(data.signedUrl);
}

// An archive item is either a file or a link to another website. "messageBox" shows the
// error if a file cannot open.
function addOpenButton(parent, archiveItem, messageBox) {
  const text = `Open ${archiveItem.title}`;
  if (archiveItem.file_path) {
    const button = addText(parent, "button", text);
    button.type = "button";
    button.className = "button button-secondary button-small";
    button.addEventListener("click", () => openArchiveFile(archiveItem, messageBox));
    return;
  }

  // The database only accepts links that start with https://, so none can run code.
  const link = addText(parent, "a", text);
  link.className = "button button-secondary button-small";
  link.href = archiveItem.link;
}

function addArchiveItems(row, item) {
  if (item.archive_items.length === 0) {
    return;
  }

  addText(row, "p", "From the archives:");
  const buttons = addText(row, "div", "");
  buttons.className = "button-row";
  buttons.style.marginBottom = "1rem";
  item.archive_items.forEach((archiveItem) => addOpenButton(buttons, archiveItem, agendaMessage));
}
