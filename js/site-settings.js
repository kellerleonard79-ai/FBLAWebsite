// Loads the settings that admins change on the Edit Site page.

// Gives null if the settings could not load.
async function loadSiteSettings() {
  const { data } = await database.from("site_settings").select("*").single();
  return data;
}

function findConstitutionAddress(settings) {
  const file = database.storage.from("constitution").getPublicUrl(settings.constitution_path);
  return file.data.publicUrl;
}
