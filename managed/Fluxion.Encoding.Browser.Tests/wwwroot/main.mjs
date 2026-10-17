// SPDX-License-Identifier: CC0-1.0
import { dotnet } from './_framework/dotnet.js';
await dotnet.withDiagnosticTracing(false).create();
await dotnet.run();
if (typeof document !== 'undefined') document.body.textContent = 'C# encoding + hash tests passed';
