import {readFileSync} from 'node:fs'

const [planPath,inputsPath]=process.argv.slice(2)
const plan=JSON.parse(readFileSync(planPath,'utf8'))
const inputs=JSON.parse(readFileSync(inputsPath,'utf8'))
const fail=message=>{throw new Error(message)}
if(inputs.cost_verified!==true) fail('Bootstrap cost attestation is not confirmed')
const changes=(plan.resource_changes??[]).filter(change=>change.mode==='managed')
const expected=new Map([
  ['oci_objectstorage_bucket.state','oci_objectstorage_bucket'],
  ['oci_objectstorage_object_lifecycle_policy.state','oci_objectstorage_object_lifecycle_policy'],
  ['oci_identity_policy.lifecycle','oci_identity_policy'],
  ...['foundation','data','workload'].map(root=>[
    `oci_identity_policy.state["${root}"]`,'oci_identity_policy'
  ])
])
if(changes.length!==expected.size) fail('Bootstrap plan has an unexpected managed-resource count')
for(const change of changes) {
  if(!expected.has(change.address) || change.type!==expected.get(change.address)) fail('Bootstrap plan contains an unapproved resource')
  if(JSON.stringify(change.change?.actions)!==JSON.stringify(['create'])) fail('Bootstrap plan contains an update, replacement or deletion')
}
const bucket=changes.find(change=>change.address==='oci_objectstorage_bucket.state')?.change?.after
if(!bucket || bucket.name!==inputs.bucket_name || bucket.access_type!=='NoPublicAccess' ||
  bucket.versioning!=='Enabled' || bucket.storage_tier!=='Standard') fail('Bootstrap bucket configuration does not match the reviewed private Standard bucket')
const groupNames=Object.keys(inputs.state_groups??{}).sort().join(',')
if(groupNames!=='data,foundation,workload') fail('Bootstrap state grants do not cover exactly the three remote roots')
console.log('Bootstrap plan policy passed: one private versioned Standard bucket, scoped state policies and lifecycle rules; creates only.')
