import {generateKeyPairSync} from 'node:crypto'
import {mkdirSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {join,resolve} from 'node:path'
import {fileURLToPath} from 'node:url'

function requireValue(ok) {
  if (!ok) throw Error('Invalid exchange configuration or response')
}

export async function exchange(env, publicKey, request=fetch, stage=()=>{}) {
  stage('OCI client settings')
  const {OCI_DOMAIN:domain,OCI_AUDIENCE:aud,OCI_CLIENT_ID:id}=env
  const secret=env.OCI_CLIENT_SECRET?.replace(/[\r\n]+$/, '')
  requireValue(/^https:\/\/[a-z0-9-]+\.identity\.oraclecloud\.com$/.test(domain) && aud && id && secret)
  stage('GitHub OIDC endpoint and permissions')
  const url=new URL(env.ACTIONS_ID_TOKEN_REQUEST_URL)
  requireValue(url.protocol==='https:' && url.hostname.endsWith('.actions.githubusercontent.com') && env.ACTIONS_ID_TOKEN_REQUEST_TOKEN)
  url.searchParams.set('audience',aud)
  const options={redirect:'error',signal:AbortSignal.timeout(30000)}
  stage('GitHub OIDC request')
  const github=await request(url,{...options,headers:{Authorization:'Bearer '+env.ACTIONS_ID_TOKEN_REQUEST_TOKEN}})
  stage('GitHub OIDC response HTTP '+github.status)
  requireValue(github.ok)
  const {value:jwt}=await github.json()
  requireValue(typeof jwt==='string' && jwt.length>0)
  const parts=jwt.split('.')
  requireValue(parts.length===3)
  const claims=JSON.parse(Buffer.from(parts[1],'base64url').toString())
  const safeClaims=['iss','aud','repository_id','workflow_ref','event_name','environment','ref','sub']
  stage('GitHub token claims '+JSON.stringify(Object.fromEntries(safeClaims.filter(k=>claims[k]!==undefined).map(k=>[k,claims[k]]))))
  stage('OCI federation request')
  const response=await request(domain+'/oauth2/v1/token',{
    ...options,method:'POST',
    headers:{Authorization:'Basic '+Buffer.from(id+':'+secret).toString('base64')},
    body:new URLSearchParams({
      grant_type:'urn:ietf:params:oauth:grant-type:token-exchange',
      requested_token_type:'urn:oci:token-type:oci-rpst',
      subject_token_type:'jwt',subject_token:jwt,public_key:publicKey,
      res_type:'githubactions',rpst_exp:'20'
    })
  })
  stage('OCI federation response HTTP '+response.status)
  const body=await response.json()
  if (!response.ok) {
    const codes=['invalid_client','invalid_grant','invalid_request','unauthorized_client','unsupported_grant_type','access_denied','invalid_scope']
    const code=codes.includes(body.error)?body.error:'unclassified'
    const detail=String(body.error_description??'').replace(/[A-Za-z0-9_-]{32,}/g,'[redacted]').replace(/\s+/g,' ').slice(0,240)
    stage('OCI federation HTTP '+response.status+' ('+code+')'+(detail?' — '+detail:''))
    throw Error('Oracle rejected token exchange')
  }
  stage('OCI resource principal token field')
  const {token}=body
  requireValue(typeof token==='string' && token.length>0)
  return token
}

async function prepare(env,stage) {
  requireValue(['compartments','foundation','data','workload'].includes(env.ROOT))
  const dir=join(env.RUNNER_TEMP,'oci-review',env.ROOT)
  mkdirSync(dir,{recursive:true,mode:0o700})
  const save=(name,value)=>writeFileSync(join(dir,name),value,{mode:0o600,flag:'wx'})
  if (env.ROOT==='compartments') {
    const {tenancy_id,region,project,environment,profile,tags}=JSON.parse(env.INPUTS_JSON)
    save('terraform.tfvars.json',JSON.stringify({tenancy_id,region,project,environment,profile,tags}))
  } else {
    save('backend.hcl',env.BACKEND_HCL)
    save('terraform.tfvars.json',env.INPUTS_JSON)
    save('evidence.json',env.EVIDENCE_JSON)
    execFileSync(process.execPath,['policies/plan.mjs',env.ROOT,dir],{
      stdio:'ignore',env:{GITHUB_SHA:env.GITHUB_SHA,EVIDENCE_SHA256:env.EVIDENCE_SHA256}
    })
  }
  stage('ephemeral signing key creation')
  const {publicKey,privateKey}=generateKeyPairSync('rsa',{
    modulusLength:2048,publicKeyEncoding:{type:'pkcs1',format:'pem'},
    privateKeyEncoding:{type:'pkcs1',format:'pem'}
  })
  const token=await exchange(env,publicKey,fetch,stage)
  stage('temporary credential storage')
  save('key.pem',privateKey)
  save('token',token)
}

if (resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  let step='protected inputs and review bundle'
  prepare(process.env,value=>{step=value}).catch(()=>{
    console.error('::error::Authentication failed at '+step+'. Credentials and response bodies withheld.')
    process.exitCode=1
  })
}
