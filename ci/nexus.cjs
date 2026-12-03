const { readFileSync } = require('node:fs');
const { createHash } = require('node:crypto');

const repository = 'syspulse';
const host = process.env.NEXUS_HOST;
const user = process.env.NEXUS_USER;
const password = process.env.NEXUS_PASSWORD;
const version = readFileSync('dist/version.txt', 'utf8').trim();
const filename = `syspulse_${version}_amd64.deb`;
const packageBytes = readFileSync(`dist/${filename}`);
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const digest = sha256(packageBytes);

async function request(path, options = {}) {
    const headers = { Authorization: 'Basic ' + Buffer.from(`${user}:${password}`).toString('base64') };
    return fetch(new URL(path, host), { ...options, headers, redirect: 'error', signal: AbortSignal.timeout(45_000) });
}

async function findAsset() {
    const query = new URLSearchParams({ repository, sha256: digest });
    const response = await request(`/service/rest/v1/search/assets?${query}`);
    if (!response.ok) throw new Error(`Search: HTTP ${response.status}`);
    const { items } = await response.json();
    return items.find(item => item.path.split('/').at(-1) === filename);
}

async function verifyAsset(asset) {
    const response = await request(`/repository/${repository}/${asset.path}`);
    if (!response.ok) throw new Error(`Download: HTTP ${response.status}`);
    if (sha256(Buffer.from(await response.arrayBuffer())) !== digest) {
        throw new Error('Nexus bytes differ from the locally built package');
    }
    console.log(`Verified ${asset.path} SHA-256 ${digest}`);
}

async function indexedAsset() {
    const response = await request('/repository/syspulse/dists/stable/main/binary-amd64/Packages');
    if (!response.ok) return null;
    const records = (await response.text()).split(/\r?\n\r?\n/).map(entry => Object.fromEntries(
        Array.from(entry.matchAll(/^(Package|Version|Architecture|Filename|SHA256): (.+)$/gm),
            ([, field, value]) => [field, value.trim()])));
    const entry = records.find(item => item.Package === repository && item.Version === version && item.Architecture === 'amd64');
    if (!entry) return null;
    if (entry.SHA256 !== digest) throw new Error('A different package already holds this version in Nexus');
    return entry;
}

async function main() {
    if (host !== 'http://127.0.0.1:8081' || !user || !password) throw new Error('Missing local Nexus configuration');
    if (process.argv[2] === 'publish') {
        const indexed = await indexedAsset();
        const existing = await findAsset();
        if (existing || indexed) {
            await verifyAsset(existing ?? { path: indexed.Filename.replace(/^\.\//, '') });
            console.log('Publication skipped: the same SHA-256 is already in Nexus');
            return;
        }
        const form = new FormData();
        form.set('apt.asset', new Blob([packageBytes], { type: 'application/vnd.debian.binary-package' }), filename);
        const response = await request('/service/rest/v1/components?repository=syspulse', { method: 'POST', body: form });
        if (!response.ok) throw new Error(`Nexus component upload: HTTP ${response.status}`);
        console.log(`Nexus component API: HTTP ${response.status}. Uploaded ${filename}`);
    } else {
        const base = '/repository/syspulse/dists/stable';
        for (let attempt = 0; attempt < 30; attempt++) {
            const entry = await indexedAsset();
            const release = await request(`${base}/Release`);
            const signed = await request(`${base}/InRelease`);
            const detached = signed.ok ? null : await request(`${base}/Release.gpg`);
            if (entry && release.ok && (signed.ok || detached.ok)) {
                console.log(`Release HTTP ${release.status}, ${signed.ok ? 'InRelease' : 'Release.gpg'} HTTP ${signed.ok ? signed.status : detached.status}`);
                const releaseText = await release.text();
                console.log(releaseText.split(/\r?\n/).filter(line => /^(Suite|Codename|Architectures|Components):/.test(line)).join('\n'));
                console.log(`Packages: ${entry.Package} ${entry.Version} ${entry.Architecture}`);
                await verifyAsset({ path: entry.Filename.replace(/^\.\//, '') });
                return;
            }
            await new Promise(resolve => setTimeout(resolve, 2000));
        }
        throw new Error('Signed APT metadata did not become available');
    }
}

main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
});
