// Connects the site to Supabase. vendor/supabase.js must load before this file.

// These keys are made to be public. The access rules in the database protect
// the data, not the keys.
const localProject = {
  url: "http://127.0.0.1:54321",
  key: "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
};

const liveProject = {
  url: "https://nukxovveayneczwmdtot.supabase.co",
  key: "sb_publishable_E7mpjj4Dd2GWf73JtvfLlA_nzIhyOxX",
};

// Both of these names mean "this computer". Testing there must never change
// the live project.
const isThisComputer = ["localhost", "127.0.0.1"].includes(location.hostname);
const project = isThisComputer ? localProject : liveProject;

const database = supabase.createClient(project.url, project.key);

// The Back button can show a saved copy of a page, even after logging out.
// Loading the page again checks who is logged in.
window.addEventListener("pageshow", function (event) {
  if (event.persisted) {
    location.reload();
  }
});
