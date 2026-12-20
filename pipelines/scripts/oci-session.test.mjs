import assert from 'node:assert/strict'
import { generateKeyPairSync } from 'node:crypto'
import test from 'node:test'
import { buildStackVars, computeMd5Fingerprint, exchange, readHclStringVar } from './oci-session.mjs'

const baseEnv = {
  OCI_DOMAIN: 'https://idcs-example.identity.oraclecloud.com',
  OCI_AUDIENCE: 'oci-oidc-github',
  OCI_CLIENT_ID: 'client-123',
  OCI_CLIENT_SECRET: 'secret-456\r\n',
  ACTIONS_ID_TOKEN_REQUEST_URL: 'https://pipelines.actions.githubusercontent.com/token',
  ACTIONS_ID_TOKEN_REQUEST_TOKEN: 'gh-oidc-req-token'
}

const fakeJwt = 'eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJyZXBvOm9yZy9hcHA6ZW52aXJvbm1lbnQ6b2NpLXBsYW4ifQ.sig'

test('exchange normalizes CRLF secrets and requests UPST token', async () => {
  const calls = []
  const mockFetch = async (url, opts) => {
    calls.push({ url: String(url), opts })
    if (String(url).includes('githubusercontent.com')) {
      return { ok: true, status: 200, json: async () => ({ value: fakeJwt }) }
    }
    return { ok: true, status: 200, json: async () => ({ token: 'oci-upst-session-token' }) }
  }

  const token = await exchange(baseEnv, 'BASE64PUBKEY', mockFetch)
  assert.equal(token, 'oci-upst-session-token')
  assert.equal(calls.length, 2)
  assert.equal(
    calls[1].opts.headers.Authorization,
    'Basic ' + Buffer.from('client-123:secret-456').toString('base64')
  )
  assert.match(calls[1].opts.body.toString(), /urn%3Aoci%3Atoken-type%3Aoci-upst/)
})

test('exchange fails closed on non-oracle domain', async () => {
  await assert.rejects(
    () => exchange({ ...baseEnv, OCI_DOMAIN: 'https://evil.example.com' }, 'KEY', async () => {
      throw new Error('should not call network')
    }),
    /Missing or invalid OCI OIDC client configuration/
  )
})

test('exchange reports safe error code when Oracle denies token', async () => {
  const stages = []
  const mockFetch = async url => {
    if (String(url).includes('githubusercontent.com')) {
      return { ok: true, status: 200, json: async () => ({ value: fakeJwt }) }
    }
    return {
      ok: false,
      status: 401,
      json: async () => ({ error: 'invalid_client', error_description: 'Client authentication failed' })
    }
  }

  await assert.rejects(() => exchange(baseEnv, 'KEY', mockFetch, s => stages.push(s)), /Oracle rejected/)
  assert.ok(stages.some(s => s.includes('invalid_client')))
})

test('computeMd5Fingerprint produces colon-separated MD5 hex', () => {
  const { publicKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    publicKeyEncoding: { type: 'spki', format: 'der' },
    privateKeyEncoding: { type: 'pkcs1', format: 'pem' }
  })
  const fp = computeMd5Fingerprint(publicKey)
  assert.match(fp, /^([0-9a-f]{2}:){15}[0-9a-f]{2}$/)
})

test('readHclStringVar extracts tenancy_id and region from tfvars', () => {
  const sample = 'tenancy_id = "ocid1.tenancy.oc1..abc"\nregion = "ap-hyderabad-1"\n'
  assert.equal(readHclStringVar(sample, 'tenancy_id'), 'ocid1.tenancy.oc1..abc')
  assert.equal(readHclStringVar(sample, 'region'), 'ap-hyderabad-1')
  assert.equal(readHclStringVar(sample, 'missing'), null)
})

test('buildStackVars assembles platform vars from individual GitHub variables and secrets', () => {
  const vars = buildStackVars('platform', {
    ENV: 'prod',
    OCI_TENANCY_ID: 'ocid1.tenancy.oc1..abc',
    ALERT_EMAIL: 'ops@example.com',
    ADMIN_CIDR: '203.0.113.10/32',
    OCI_GROUP_DISCOVERY: 'ocid1.group.oc1..1',
    OCI_GROUP_PLANNER: 'ocid1.group.oc1..2',
    OCI_GROUP_WORKLOAD: 'ocid1.group.oc1..3',
    OCI_GROUP_STORAGE: 'ocid1.group.oc1..4',
    OCI_GROUP_BACKUP: 'ocid1.group.oc1..5',
    OCI_GROUP_RECOVERY: 'ocid1.group.oc1..6',
    OCI_GROUP_OPERATOR: 'ocid1.group.oc1..7'
  })
  assert.equal(vars.tenancy_id, 'ocid1.tenancy.oc1..abc')
  assert.equal(vars.network.admin_cidr, '203.0.113.10/32')
  assert.equal(vars.groups.operator, 'ocid1.group.oc1..7')
})
