// Publishes firestore.rules to the mashtal-1 project through the Firebase
// Rules API, using the service account in GOOGLE_APPLICATION_CREDENTIALS.
// The firebase CLI needs extra project roles (Service Usage) that the
// default Firebase Admin SDK service account lacks; this API needs only the
// Rules permissions that account already has.
const fs = require('fs');
const path = require('path');
const { GoogleAuth } = require('google-auth-library');

const project = process.env.FIREBASE_PROJECT || 'mashtal-1';
const api = `https://firebaserules.googleapis.com/v1/projects/${project}`;

async function main() {
  const source = fs.readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8');
  const auth = new GoogleAuth({ scopes: ['https://www.googleapis.com/auth/firebase', 'https://www.googleapis.com/auth/cloud-platform'] });
  const client = await auth.getClient();

  const ruleset = await client.request({
    url: `${api}/rulesets`,
    method: 'POST',
    data: { source: { files: [{ name: 'firestore.rules', content: source }] } },
  });
  const name = ruleset.data.name;
  console.log(`Created ${name}`);

  await client.request({
    url: `${api}/releases/cloud.firestore`,
    method: 'PATCH',
    data: { release: { name: `projects/${project}/releases/cloud.firestore`, rulesetName: name } },
  });
  console.log(`Released ${name} as the live Firestore rules of ${project}`);
}

main().catch((e) => {
  const detail = e.response?.data?.error?.message || e.message;
  console.error(`Publishing the rules failed: ${detail}`);
  process.exit(1);
});
