// Shows the SGA calendar on the home page and the dashboard. Admins choose the
// calendar on the Edit Site page.
//
// The page that uses this needs the same calendar parts that index.html has.

async function showCalendar() {
  const settings = await loadSiteSettings();
  if (!settings) {
    showMessage(document.querySelector("#calendar-message"), "error",
      "Error: the calendar could not load. Check your internet and reload the page.");
    return;
  }

  if (settings.calendar_url === "") {
    document.querySelector("#no-calendar").hidden = false;
    return;
  }
  // The database only accepts Google Calendar links here.
  document.querySelector("#calendar").src = settings.calendar_url;
  document.querySelector("#calendar-link").href = settings.calendar_url;
  document.querySelector("#calendar-box").hidden = false;
}
