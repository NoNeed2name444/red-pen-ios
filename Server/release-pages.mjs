const terms = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/";
const contactPattern = /^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/;

function contactAddress(email) {
  const address = email?.trim();
  if (address && (address.length > 254 || !contactPattern.test(address))) {
    throw new Error("STUDY_SUPPORT_EMAIL must be a public support email address.");
  }
  return address;
}

export function releasePages(email) {
  const address = contactAddress(email);
  const contact = address
    ? `<p>Email <a href="mailto:${address}">${address}</a> for support or privacy requests. Please omit patient details.</p>`
    : "<p>In the app, open Settings → Account and sync → Support to send a report.</p>";
  const pages = {
    "/privacy": ["Privacy policy", `
      <p>Stethoscore is a medical study app for educational use. Use fictional cases and exclude patient information from your study material.</p>
      <h2>Study library</h2>
      <p>Saved sets, progress and recordings are stored on your device. If you choose to sync, Stethoscore stores a copy of your supported sets and study activity on its server. Sync does not upload original files or recordings. Backups and sets you export are handled by the destination you choose.</p>
      <h2>Accounts</h2>
      <p>Sign in with Apple verifies your account. Stethoscore stores an account identifier, the Apple authorization needed to disconnect the account, and device sessions. Stethoscore does not request your name or Apple email address at sign-in. Open Settings → Account and sync → Delete account to remove the synced library, revoke access for linked devices and disconnect Apple sign-in. You can also clear the library on a device from the account screen.</p>
      <h2>Optional AI tools</h2>
      <p>With your permission, the app sends the study text, images, transcripts or answers needed for your request through the Stethoscore server to Anthropic. Accuracy checks can send medical search terms to Europe PMC, MedlinePlus and openFDA. Background drafts are stored encrypted by Stethoscore and expire after seven days in the queue or seven days after completion or failure. You can delete them from Home. Use Settings → Privacy and AI to stop sharing for new requests. Requests already sent may finish. See <a href="https://www.anthropic.com/legal/privacy">Anthropic’s privacy information</a>.</p>
      <h2>Speech, reminders and diagnostics</h2>
      <p>On iOS, transcription uses Apple’s on-device speech recognition. Android dictation and read-aloud use the installed speech provider. Android asks for offline recognition, and the provider’s capabilities and privacy settings determine whether speech processing uses a network. An AI voice exercise may send the written transcript after you allow AI sharing. Stethoscore uses microphone, camera and notification permissions for the features you choose. The app keeps optional crash and hang counts on the device until you attach them to a support report.</p>
      <h2>Support and purchases</h2>
      <p>Support reports contain the message and technical details you choose to send. The support inbox shows reports from the last 90 days. Account deletion removes reports linked to your account. Apple processes App Store purchases. The app uses StoreKit to check and restore access where products are available.</p>
      <p>Stethoscore does not use your study activity to track you across other companies’ apps or sites.</p>
      <h2>Contact</h2>${contact}
    `],
    "/support": ["Stethoscore support", `
      <p>Stethoscore is a study aid for students preparing for medical exams.</p>
      <h2>Get help</h2>${contact}
      <p>From the app, choose Settings → Account and sync → Support. Include the report reference in any follow-up.</p>
      <h2>Accounts and libraries</h2>
      <p>Use Settings → Account and sync to sign in, pair a device, sync your library or delete your account. To keep a copy before deleting an account, export a backup from Manage library.</p>
      <h2>AI sharing</h2>
      <p>Use Settings → Privacy and AI to review or turn off sharing with Anthropic. You can continue with saved sets without AI.</p>
      <p><a href="/privacy">Privacy policy</a> · <a href="${terms}">Terms of use</a></p>
    `]
  };

  return (req, res) => {
    if (!["GET", "HEAD"].includes(req.method) || !Object.hasOwn(pages, req.url)) return false;
    const [title, content] = pages[req.url];
    res.writeHead(200, {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "public, max-age=300",
      "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'",
      "x-content-type-options": "nosniff"
    });
    const html = `<!doctype html><html lang="en"><meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>${title} · Stethoscore</title>
      <style>
        :root{color-scheme:light dark}body{margin:0;font:1rem/1.6 system-ui}
        main{max-width:42rem;margin:auto;padding:2rem 1.25rem}h1,h2{line-height:1.25}h2{margin-top:1.8rem}
      </style>
      <main><h1>${title}</h1>${content}</main></html>`;
    res.end(req.method === "HEAD" ? undefined : html);
    return true;
  };
}
