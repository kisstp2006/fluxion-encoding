// SPDX-License-Identifier: CC0-1.0
import { pathToFileURL } from 'node:url';
const { default: run } = await import(pathToFileURL(process.argv[2]).href);
await run();
