// SPDX-License-Identifier: MIT OR Apache-2.0
import fs from 'node:fs/promises';
import assert from 'node:assert/strict';
import { loadEncoding } from '../../../web/fluxion_encoding.mjs';
const path = process.argv[2];
const runtime = await loadEncoding(await fs.readFile(path));
const api = runtime.exports;
assert.equal(api.fx_encoding_abi_version(), 1);
const input = runtime.allocate(64), output = runtime.allocate(128), count = runtime.allocate(4);
try {
    runtime.memory().set(new TextEncoder().encode('flux'), input);
    assert.equal(api.fx_encoding_base64_encode(output,128,input,4,0,count),0);
    const length = new DataView(runtime.memory().buffer).getUint32(count,true);
    assert.equal(new TextDecoder().decode(runtime.memory().subarray(output,output+length)),'Zmx1eA==');
    assert.equal(api.fx_encoding_base64_decode(input,64,output,length,0,count),0);
    assert.equal(new TextDecoder().decode(runtime.memory().subarray(input,input+4)),'flux');
    runtime.memory().set(new TextEncoder().encode('Zg='),input);
    assert.equal(api.fx_encoding_base64_decode(output,128,input,3,0,count),3);
    // Growing memory invalidates previous typed views; memory() always gives a current view.
    const large=runtime.allocate(2*1024*1024);runtime.memory()[large]=42;assert.equal(runtime.memory()[large],42);runtime.free(large);
} finally {runtime.free(input);runtime.free(output);runtime.free(count);}
console.log('Browser-compatible encoding WASM tests passed');
