// Fills in the About page: the About text, constitution, officers, committees,
// and contact details.
//
// People typed most of this text, so it is only shown with textContent, never
// innerHTML. That way typed code cannot run.

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
  return element;
}

function showLoadError(boxId, name) {
  showMessage(document.querySelector(boxId), "error",
    `Error: ${name} could not load. Check your internet and reload the page.`);
}

// ---------- About text and constitution ----------

function showAboutText(settings) {
  document.querySelector("#about-text").textContent =
    settings.about_text || "There is nothing here yet.";
}

function showConstitution(settings) {
  if (settings.constitution_path) {
    document.querySelector("#constitution-link").href = findConstitutionAddress(settings);
    document.querySelector("#constitution").hidden = false;
  }
}

// ---------- Contact details ----------

function addLink(list, text, address) {
  const link = addText(addText(list, "li", ""), "a", text);
  link.href = address;
}

function showContact(settings) {
  const list = document.querySelector("#contact-list");

  if (settings.contact_email) {
    addLink(list, settings.contact_email, `mailto:${settings.contact_email}`);
  }
  if (settings.address) {
    addText(list, "li", settings.address);
  }
  // The database only accepts links that start with https://, so none can run code.
  if (settings.instagram_url) {
    addLink(list, "Instagram", settings.instagram_url);
  }
  if (settings.facebook_url) {
    addLink(list, "Facebook", settings.facebook_url);
  }
  if (settings.youtube_url) {
    addLink(list, "YouTube", settings.youtube_url);
  }

  document.querySelector("#no-contact").hidden = list.children.length > 0;
}

async function showSettings() {
  const settings = await loadSiteSettings();
  if (!settings) {
    showLoadError("#about-message", "the About text");
    showLoadError("#contact-message", "the contact details");
    return;
  }

  showAboutText(settings);
  showConstitution(settings);
  showContact(settings);
}

// ---------- Officers ----------

function makeOfficerCard(groupName, officers) {
  const card = document.createElement("div");
  card.className = "card";
  addText(card, "h3", `${groupName} officers`);

  const list = addText(card, "ul", "");
  officers
    .filter((officer) => officer.group_name === groupName)
    .forEach((officer) => addText(list, "li", `${officer.member_position}: ${officer.full_name}`));
  return card;
}

async function showOfficers() {
  const { data: officers, error } = await database.rpc("public_officers");
  if (error) {
    showLoadError("#officers-message", "the officers");
    return;
  }

  // The groups come from the officers themselves, so a new group still shows. A Set
  // keeps one of each, in the order that the database sent.
  const groupNames = [...new Set(officers.map((officer) => officer.group_name))];
  document.querySelector("#no-officers").hidden = officers.length > 0;
  document.querySelector("#officer-list").replaceChildren(
    ...groupNames.map((groupName) => makeOfficerCard(groupName, officers)));
}

// ---------- Committees ----------

function makeCommitteeCard(committee) {
  const card = document.createElement("div");
  card.className = "card";
  addText(card, "h3", committee.name);
  if (committee.description) {
    addText(card, "p", committee.description);
  }
  return card;
}

async function showCommittees() {
  const { data: committees, error } = await database
    .from("committees")
    .select("id, name, description")
    .order("name");
  if (error) {
    showLoadError("#committees-message", "the committees");
    return;
  }

  document.querySelector("#no-committees").hidden = committees.length > 0;
  document.querySelector("#committee-list").replaceChildren(...committees.map(makeCommitteeCard));
}

showSettings();
showOfficers();
showCommittees();
