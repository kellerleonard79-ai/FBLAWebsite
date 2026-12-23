// The forms that change the sign-up switch, About text, calendar, and contact
// details. Each form saves only its own settings.

const signupForm = document.querySelector("#signup-form");
const aboutForm = document.querySelector("#about-form");
const calendarForm = document.querySelector("#calendar-form");
const contactForm = document.querySelector("#contact-form");

function fillSettingsForms(settings) {
  signupForm.elements["signup-status"].value = settings.signup_is_open ? "open" : "closed";
  aboutForm.elements["about-text"].value = settings.about_text;
  calendarForm.elements["calendar-url"].value = settings.calendar_url;
  contactForm.elements["contact-email"].value = settings.contact_email;
  contactForm.elements["contact-address"].value = settings.address;
  contactForm.elements["instagram-url"].value = settings.instagram_url;
  contactForm.elements["facebook-url"].value = settings.facebook_url;
  contactForm.elements["youtube-url"].value = settings.youtube_url;
}

async function loadSettings() {
  const settings = await loadSiteSettings();
  if (!settings) {
    // The forms stay hidden. Saving them while they are empty would erase the
    // real settings.
    showMessage(document.querySelector("#settings-message"), "error",
      "Error: the site settings could not load. Check your internet and reload the page.");
    return;
  }

  fillSettingsForms(settings);
  showConstitution(settings);
  document.querySelector("#settings").hidden = false;
}

// "changes" holds the settings to save. The table has one row, and its id is 1.
function saveRow(changes) {
  return database.from("site_settings").update(changes).eq("id", 1).select("id").single();
}

async function saveSettings(changes, messageBox, successText) {
  const { error } = await saveRow(changes);
  if (error) {
    showMessage(messageBox, "error",
      "Error: this was not saved. Check your internet and try again. If it still does not " +
      "work, reload the page.");
  } else {
    showMessage(messageBox, "success", successText);
  }
  return false;
}

// ---------- One function for each form ----------

const signupMessage = document.querySelector("#signup-message");
const aboutMessage = document.querySelector("#about-message");
const calendarMessage = document.querySelector("#calendar-message");
const contactMessage = document.querySelector("#contact-message");

function saveSignup() {
  const isOpen = signupForm.elements["signup-status"].value === "open";
  return saveSettings({ signup_is_open: isOpen }, signupMessage,
    isOpen ? "Success: sign-ups are on." : "Success: sign-ups are off.");
}

function saveAbout() {
  const text = aboutForm.elements["about-text"].value.trim();
  return saveSettings({ about_text: text }, aboutMessage, "Success: the About text was saved.");
}

function saveCalendar() {
  const link = calendarForm.elements["calendar-url"].value;
  return saveSettings({ calendar_url: link }, calendarMessage, "Success: the calendar was saved.");
}

function saveContact() {
  const changes = {
    contact_email: contactForm.elements["contact-email"].value,
    address: contactForm.elements["contact-address"].value.trim(),
    instagram_url: contactForm.elements["instagram-url"].value,
    facebook_url: contactForm.elements["facebook-url"].value,
    youtube_url: contactForm.elements["youtube-url"].value,
  };
  return saveSettings(changes, contactMessage, "Success: the contact details were saved.");
}

setUpForm(signupForm, signupMessage, saveSignup);
setUpForm(aboutForm, aboutMessage, saveAbout);
setUpForm(calendarForm, calendarMessage, saveCalendar);
setUpForm(contactForm, contactMessage, saveContact);
