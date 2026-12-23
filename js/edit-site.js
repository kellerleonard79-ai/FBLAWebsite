// Starts the Edit Site page: checks permission and loads each part.
// The rest is in the other files that start with "edit-site-".
//
// People typed most of what this page shows, so these files only use textContent
// for it, never innerHTML. That way typed code cannot run.

// "single" in each save and delete on this page gives an error if no row changed.
// The old site did not check, so a blocked save still said "Saved".

async function startEditSite() {
  const member = await memberReady;
  if (!member) {
    return;
  }

  // The database checks this too. Here it only decides what to show.
  if (!member.permissions.includes("edit_site")) {
    showOnly(`<h1 class="page-title">Edit Site</h1>
      <p role="status">Your role cannot edit the site.</p>`);
    return;
  }

  await Promise.all([loadAnnouncements(), loadSettings(), loadNewsletter()]);
}

startEditSite();
