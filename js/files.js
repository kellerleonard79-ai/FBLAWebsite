// Small jobs for uploading and opening files.

// The storage areas for archives and work have the same limit. Checking on the page
// saves a long upload.
const largestFile = 20 * 1024 * 1024;

// Storage refuses some symbols and very long names. The random id keeps two files
// with the same name apart.
function makeSafeName(file) {
  const safeName = file.name.replace(/[^\w.-]/g, "_").slice(-100);
  return `${crypto.randomUUID()}-${safeName}`;
}

// "bucket" is the storage area. "name" is what the error calls the file. The link works
// for 60 seconds, which is only meant to be enough to open it.
async function openStoredFile(bucket, path, name, messageBox) {
  clearMessage(messageBox);
  const { data, error } = await database.storage.from(bucket).createSignedUrl(path, 60);
  if (error) {
    showMessage(messageBox, "error",
      `Error: could not open ${name}. Check your internet, reload the page, and try again.`);
    return;
  }
  location.assign(data.signedUrl);
}
