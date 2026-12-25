// Starts the archives page: checks permission and loads the items.
// The rest is in archive-list.js, archive-form.js, archive-save.js, and
// archive-delete.js.
//
// Members typed most of what this page shows, so these files only use
// textContent for it, never innerHTML. That way typed code cannot run.

const archivesMessage = document.querySelector("#archives-message");

// The other archive files use these three.
let currentMember = null;
let items = [];
// The add and edit forms need the list of roles, so their buttons stay hidden without it.
let hasRoleChoices = false;

async function loadItems() {
  const { data, error } = await database
    .from("archive_items")
    .select("*, added_by_name, roles(rank)")
    .order("added_at", { ascending: false });
  if (error) {
    showMessage(archivesMessage, "error",
      "Error: the archives could not load. Check your internet and reload the page.");
    return;
  }

  items = data;
  showFilterChoices();
  showItems();
}

// Loads the items again after one was saved or deleted.
async function showChanges(messageType, messageText) {
  showMessage(archivesMessage, messageType, messageText);
  await loadItems();
  focusHeading(document.querySelector("#items-title"), archivesMessage);
}

async function startArchives() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  if (!currentMember.permissions.includes("view_archives")) {
    showOnly(`<h1 class="page-title">Archives</h1>
      <p role="status">Your role cannot use the archives.</p>`);
    return;
  }

  if (currentMember.permissions.includes("upload_archives")) {
    hasRoleChoices = await showRoleChoices();
    document.querySelector("#add-item").hidden = !hasRoleChoices;
    if (!hasRoleChoices) {
      showMessage(archivesMessage, "error",
        "Error: the add and edit forms could not load. Check your internet and reload the page.");
    }
  }
  // An old officer may have a lower role now than the one they had.
  const oldTerm = currentMember.oldTerms.find((term) => term.role_rank > currentMember.roles.rank);
  if (oldTerm) {
    showOldAccess(oldTerm, `the archive items for the ${oldTerm.role} role`);
  }
  await loadItems();
}

startArchives();
