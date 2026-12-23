// Adds a visitor's email address to the newsletter list.

const newsletterForm = document.querySelector("#newsletter-form");
const newsletterMessage = document.querySelector("#newsletter-message");
const newsletterEmail = document.querySelector("#newsletter-email");

async function joinNewsletter() {
  const { error } = await database.rpc("join_newsletter", { new_email: newsletterEmail.value });
  if (error) {
    showMessage(newsletterMessage, "error",
      "Error: your email was not added. Check the address and your internet, then try again.");
    return false;
  }

  newsletterForm.reset();
  // An address that was already on the list gets this same message.
  showMessage(newsletterMessage, "success", "Success: your email is on the newsletter list.");
  return false;
}

setUpForm(newsletterForm, newsletterMessage, joinNewsletter);
