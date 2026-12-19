import {generateKeyPairSync} from 'node:crypto'
import {mkdirSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {join,resolve} from 'node:path'
import {fileURLToPath} from 'node:url'

function requireValue(ok) {
  if (!ok) throw Error('Invalid exchange configuration or response')
}

export async function exchange(env, publicKey, request=fetch) {
  const {OCI_DOMAIN:domain,OCI_AUDIENCE:aud,OCI_CLIENT_ID:id,OCI_CLIENT_SECRET:secret}=env
  requireValue(/^https:\/\/[a-z0-9-]+\.identity\.oraclecloud\.com$/.test(domain) && aud && id && secret)
  const url=new URL(env.ACTIONS_ID_TOKEN_REQUEST_URL)
  requireValue(url.protocol==='https:' && url.hostname.endsWith('.actions.githubusercontent.com') && env.ACTIONS_ID_TOKEN_REQUEST_TOKEN)
  url.searchParams.set('audience',aud)
  const options={redirect:'error',signal:AbortSignal.timeout(30000)}
  const github=await request(url,{...options,headers:{Authorization:'Bearer '+env.ACTIONS_ID_TOKEN_REQUEST_TOKEN}})
  requireValue(github.ok)
  const {value:jwt}=await github.json()
  requireValue(typeof jwt==='string' && jwt.length>0)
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
  requireValue(response.ok)
  const {token}=await response.json()
  requireValue(typeof token==='string' && token.length>0)
  return token
}

async function prepare(env) {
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
  const {publicKey,privateKey}=generateKeyPairSync('rsa',{
    modulusLength:2048,publicKeyEncoding:{type:'spki',format:'pem'},
    privateKeyEncoding:{type:'pkcs1',format:'pem'}
  })
  const token=await exchange(env,publicKey)
  save('key.pem',privateKey)
  save('token',token)
}

if (resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  prepare(process.env).catch(()=>{
    console.error('Review bundle validation or OCI federation failed. No credentials logged.')
    process.exitCode=1
  })
}
