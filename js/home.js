// Shows the announcements and the calendar on the home page.
//
// Admins typed this text, so it is only shown with textContent, never innerHTML.
// That way typed code cannot run.

// ---------- Announcements ----------

function makeAnnouncement(announcement) {
  const card = document.createElement("article");
  card.className = "card";

  const title = document.createElement("h3");
  title.textContent = announcement.title;

  const date = document.createElement("p");
  date.textContent = new Date(announcement.published_at)
    .toLocaleDateString("en-US", { dateStyle: "long" });

  const body = document.createElement("p");
  body.textContent = announcement.body;
  // Keeps the line breaks that the admin typed.
  body.style.whiteSpace = "pre-line";

  card.append(title, date, body);
  return card;
}

async function showAnnouncements() {
  // The database sends hidden announcements to admins, so leave those out here.
  const { data, error } = await database
    .from("announcements")
    .select("id, title, body, published_at")
    .eq("is_published", true)
    .order("published_at", { ascending: false });
  if (error) {
    showMessage(document.querySelector("#announcements-message"), "error",
      "Error: the announcements could not load. Check your internet and reload the page.");
    return;
  }

  document.querySelector("#no-announcements").hidden = data.length > 0;
  document.querySelector("#announcement-list").replaceChildren(...data.map(makeAnnouncement));
}

// ---------- Calendar ----------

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

showAnnouncements();
showCalendar();
