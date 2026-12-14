import { cp, mkdir, rm } from 'node:fs/promises';
import { join } from 'node:path';

const output = join(process.cwd(), 'dist');
const publicFiles = ['index.html', 'styles.css', 'app.js', 'logo.svg', 'favicon.svg'];

await rm(output, { recursive: true, force: true });
await mkdir(output, { recursive: true });
for (const file of publicFiles) {
  await cp(join(process.cwd(), file), join(output, file));
}
await cp(join(process.cwd(), 'assets'), join(output, 'assets'), { recursive: true });
console.log(`Built ${publicFiles.length} static marketplace files in dist/.`);
