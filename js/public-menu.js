// Shows Dashboard instead of Join and Login to someone who is logged in. Every public
// page uses this. js/layout.js cannot check who is logged in, because it runs before
// Supabase loads.

async function checkPublicMenu() {
  const { data } = await database.auth.getSession();
  if (data.session) {
    document.querySelector("#menu").innerHTML = makeList(loggedInLinks);
    showLoggedInFooter();
  }
}

checkPublicMenu();
