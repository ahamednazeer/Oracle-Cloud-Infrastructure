import { createHash, generateKeyPairSync } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

function requireValue(ok, message = 'Invalid OCI OIDC configuration or response') {
  if (!ok) throw new Error(message)
}

export function computeMd5Fingerprint(spkiDer) {
  const hex = createHash('md5').update(spkiDer).digest('hex')
  return hex.match(/.{2}/g).join(':')
}

export function readHclStringVar(tfvarsText, name) {
  const match = tfvarsText.match(new RegExp(`^\\s*${name}\\s*=\\s*"([^"]+)"`, 'm'))
  return match ? match[1] : null
}

export async function exchange(env, publicKeyBase64, request = fetch, stage = () => {}) {
  stage('OCI client settings')
  const { OCI_DOMAIN: domain, OCI_AUDIENCE: aud, OCI_CLIENT_ID: id } = env
  const secret = env.OCI_CLIENT_SECRET?.replace(/[\r\n]+$/, '')
  requireValue(
    /^https:\/\/[a-z0-9-]+\.identity\.oraclecloud\.com$/.test(domain) && aud && id && secret,
    'Missing or invalid OCI OIDC client configuration'
  )

  stage('GitHub OIDC endpoint')
  const url = new URL(env.ACTIONS_ID_TOKEN_REQUEST_URL)
  requireValue(
    url.protocol === 'https:' &&
      url.hostname.endsWith('.actions.githubusercontent.com') &&
      env.ACTIONS_ID_TOKEN_REQUEST_TOKEN,
    'Missing GitHub OIDC request URL or token (ensure id-token: write permission)'
  )
  url.searchParams.set('audience', aud)

  const options = { redirect: 'error', signal: AbortSignal.timeout(30000) }
  stage('GitHub OIDC request')
  const github = await request(url, {
    ...options,
    headers: { Authorization: 'Bearer ' + env.ACTIONS_ID_TOKEN_REQUEST_TOKEN }
  })
  stage('GitHub OIDC HTTP ' + github.status)
  requireValue(github.ok, 'GitHub OIDC token request failed')

  const { value: jwt } = await github.json()
  requireValue(typeof jwt === 'string' && jwt.split('.').length === 3, 'Invalid GitHub OIDC JWT')

  stage('OCI token exchange')
  const response = await request(domain + '/oauth2/v1/token', {
    ...options,
    method: 'POST',
    headers: { Authorization: 'Basic ' + Buffer.from(id + ':' + secret).toString('base64') },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:token-exchange',
      requested_token_type: 'urn:oci:token-type:oci-upst',
      subject_token_type: 'jwt',
      subject_token: jwt,
      public_key: publicKeyBase64
    })
  })
  stage('OCI token exchange HTTP ' + response.status)
  const body = await response.json()
  if (!response.ok) {
    const allowedCodes = [
      'invalid_client',
      'invalid_grant',
      'invalid_request',
      'unauthorized_client',
      'unsupported_grant_type',
      'access_denied',
      'invalid_scope'
    ]
    const code = allowedCodes.includes(body.error) ? body.error : 'unclassified'
    const detail = String(body.error_description ?? '')
      .replace(/[A-Za-z0-9_-]{32,}/g, '[redacted]')
      .replace(/\s+/g, ' ')
      .slice(0, 240)
    stage(`OCI federation HTTP ${response.status} (${code})${detail ? ' — ' + detail : ''}`)
    throw new Error('Oracle rejected OIDC token exchange')
  }

  const { token } = body
  requireValue(typeof token === 'string' && token.length > 0, 'Missing OCI session token')
  return token
}

export async function prepare(env, stage = () => {}) {
  const validStacks = ['bootstrap', 'platform', 'data', 'application']
  const validEnvs = ['dev', 'prod']
  requireValue(validEnvs.includes(env.ENV), 'Unsupported ENV: ' + env.ENV)
  requireValue(validStacks.includes(env.STACK), 'Unsupported STACK: ' + env.STACK)

  const tfvarsPath = join(process.cwd(), 'environments', 'oci', env.ENV, `${env.STACK}.tfvars`)
  requireValue(existsSync(tfvarsPath), `Missing GitOps config file: ${tfvarsPath}`)
  const tfvarsText = readFileSync(tfvarsPath, 'utf8')

  const tenancyId = env.OCI_TENANCY_ID?.trim() || readHclStringVar(tfvarsText, 'tenancy_id')
  const region = env.OCI_REGION?.trim() || readHclStringVar(tfvarsText, 'region')
  requireValue(
    typeof tenancyId === 'string' && tenancyId.startsWith('ocid1.tenancy.'),
    'Unable to resolve valid tenancy_id from OCI_TENANCY_ID or tfvars'
  )
  requireValue(typeof region === 'string' && region.length > 0, 'Unable to resolve region from OCI_REGION or tfvars')

  const workDir = join(env.RUNNER_TEMP, 'oci-work', env.STACK)
  mkdirSync(workDir, { recursive: true, mode: 0o700 })

  if (env.SECRET_VARS_JSON?.trim()) {
    const parsed = JSON.parse(env.SECRET_VARS_JSON)
    requireValue(parsed && typeof parsed === 'object' && !Array.isArray(parsed), 'SECRET_VARS_JSON must be a JSON object')
    writeFileSync(join(workDir, 'secrets.tfvars.json'), JSON.stringify(parsed), { mode: 0o600 })
  }

  stage('ephemeral RSA key generation')
  const { publicKey, privateKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    publicKeyEncoding: { type: 'spki', format: 'der' },
    privateKeyEncoding: { type: 'pkcs1', format: 'pem' }
  })

  const token = await exchange(env, publicKey.toString('base64'), fetch, stage)
  const fingerprint = computeMd5Fingerprint(publicKey)

  const ociDir = join(env.HOME || homedir(), '.oci')
  mkdirSync(ociDir, { recursive: true, mode: 0o700 })
  const keyPath = join(ociDir, 'key.pem')
  const tokenPath = join(ociDir, 'token')
  const configPath = join(ociDir, 'config')

  writeFileSync(keyPath, privateKey, { mode: 0o600 })
  writeFileSync(tokenPath, token, { mode: 0o600 })
  const configBody = [
    '[DEFAULT]',
    `tenancy=${tenancyId}`,
    `region=${region}`,
    `key_file=${keyPath}`,
    `fingerprint=${fingerprint}`,
    `security_token_file=${tokenPath}`,
    ''
  ].join('\n')
  writeFileSync(configPath, configBody, { mode: 0o600 })
  stage('OCI SecurityToken config ready')
}

if (resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const steps = []
  prepare(process.env, value => steps.push(value)).catch(error => {
    console.error(
      '::error::' +
        String(error.message).replace(/[\r\n]/g, ' ').slice(0, 300) +
        ' | Diagnostics: ' +
        steps.join(' -> ')
    )
    process.exitCode = 1
  })
}
