// Shows the archive items that are linked to an agenda item, and opens them.
// js/meeting-links-form.js adds and removes them. The Officer Handoff page uses
// addOpenButton too.
//
// The database only sends the items that this member's role can open.

// An archive item is either a file or a link to another website. "messageBox" shows the
// error if a file cannot open.
function addOpenButton(parent, archiveItem, messageBox) {
  const text = `Open ${archiveItem.title}`;
  if (!archiveItem.file_path) {
    addOpenLink(parent, text, archiveItem.link);
    return;
  }

  // The text already says what it opens, so this does not need addButton's longer label.
  const button = addText(parent, "button", text);
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.addEventListener("click", () =>
    openStoredFile("archives", archiveItem.file_path, `"${archiveItem.title}"`, messageBox));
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
