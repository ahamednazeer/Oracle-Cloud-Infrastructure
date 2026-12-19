import test from 'node:test'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {readFileSync} from 'node:fs'
import {evidence,evaluate,inspect} from './plan.mjs'

const commit='a'.repeat(40), now=Date.now()
const attestation={root:'data',commit,measuredAt:new Date(now),approvedCounts:{oci_core_volume:1,oci_core_volume_backup_policy:0,oci_core_volume_backup_policy_assignment:0,
  oci_objectstorage_bucket:0,oci_objectstorage_object_lifecycle_policy:0,oci_identity_policy:0,oci_identity_dynamic_group:0},
  monthlyUSD:0,homeRegionVerified:true,quotasVerified:true,pricingVerified:true,usageVerified:true,diskBudgetGB:100}
const resource=(type,after)=>({type,mode:'managed',provider_name:'registry.terraform.io/oracle/oci',change:{actions:['create'],after}})
const disk=resource('oci_core_volume',{size_in_gbs:100,vpus_per_gb:10})
const hash=path=>createHash('sha256').update(readFileSync(new URL('../terraform/'+path,import.meta.url))).digest('hex')
test('only the matching reserved IP create may defer the NAT identity',()=>{
  const path='modules/network/main.tf', e={reviewedFiles:{[path]:hash(path)}}
  const nat=resource('oci_core_nat_gateway',{block_traffic:false})
  nat.address='module.network.oci_core_nat_gateway.private'
  nat.name='private'
  nat.change.after_unknown={public_ip_id:true}
  const ip=resource('oci_core_public_ip',{lifetime:'RESERVED'})
  ip.name='egress'
  ip.address='module.network.oci_core_public_ip.egress'
  const refs=['oci_core_public_ip.egress.id','oci_core_public_ip.egress']
  const cfg={type:nat.type,name:nat.name,expressions:{public_ip_id:{references:refs}}}
  const p={resource_changes:[ip,nat],configuration:{root_module:{module_calls:{network:{module:{resources:[cfg]}}}}}}
  inspect(nat,e,p)
  assert.throws(()=>inspect(nat,{},p))
  refs.push('var.other')
  assert.throws(()=>inspect(nat,e,p))
  refs.pop()
  nat.change.actions=['update']
  assert.throws(()=>inspect(nat,e,p))
  for(const c of [nat,ip]) {
    c.change.actions=['delete','create']
    assert.throws(()=>inspect(c,e,p))
  }
})
test('unknown IAM statement bound to reviewed role template and source compartment',()=>{
  const iam=resource('oci_identity_policy',{})
  iam.name='roles'
  iam.index='storage'
  iam.address='oci_identity_policy.roles["storage"]'
  iam.change.after_unknown={statements:[true]}
  const path='foundation/iam.tf',e={root:'foundation',reviewedFiles:{[path]:hash(path)}}
  const r={type:iam.type,name:'roles',expressions:{statements:{references:['var.groups','each.value','each.key']}}}
  const project={...resource('oci_identity_compartment',{}),address:'oci_identity_compartment.project'}
  const p={resource_changes:[project,iam],configuration:{root_module:{resources:[r]}}}
  inspect(iam,e,p)
  assert.throws(()=>inspect(iam,{root:'foundation'},p))
  iam.change.actions=['update']
  assert.throws(()=>inspect(iam,e,p))
})
test('missing metrics threshold and lifecycle event destination',()=>{
  const e={instance:'vm',topic:'topic'}
  const alarm=resource('oci_monitoring_alarm',{is_enabled:true,namespace:'oci_compute_infrastructure_health',
    pending_duration:'PT10M',severity:'CRITICAL',destinations:['topic'],query:'instance_status[1m]{resourceId = "vm"}.absent()'})
  alarm.name='missing'
  inspect(alarm,e)
  alarm.change.after.pending_duration='PT1M'
  assert.throws(()=>inspect(alarm,e))
  const event=resource('oci_events_rule',{is_enabled:true,condition:JSON.stringify({data:{resourceId:['vm']},
    eventType:['begin','end'].map(p=>'com.oraclecloud.computeapi.terminateinstance.'+p)}),
    actions:[{actions:[{is_enabled:true,action_type:'ONS',topic_id:'topic'}]}]})
  event.name='lifecycle'
  event.index='terminate'
  inspect(event,e)
  assert.throws(()=>inspect(event,{...e,topic:'other'}))
})
test('private logical backups include growth and state versions',()=>{
  const bucket=resource('oci_objectstorage_bucket',{name:'dumps',access_type:'NoPublicAccess',versioning:'Disabled',storage_tier:'Standard'})
  const b={daily_bytes:10,headroom_bytes:5,state_bytes:5,other_bytes:0,standard_limit_bytes:50}
  const p={variables:{logical_backup:{value:b}}},e={bucket:'dumps',logical_backup:b}
  inspect(bucket,e,p)
  b.daily_bytes=11
  assert.throws(()=>inspect(bucket,e,p))
  b.daily_bytes=10
  bucket.change.after.access_type='ObjectRead'
  assert.throws(()=>inspect(bucket,e,p))
})
test('backup retention and shared free slots',()=>{
  const policy=resource('oci_core_volume_backup_policy',{schedules:[{period:'ONE_DAY',backup_type:'INCREMENTAL',retention_seconds:259200}]})
  inspect(policy,{otherBackupSlots:1})
  assert.throws(()=>inspect(policy,{otherBackupSlots:2}))
  assert.throws(()=>inspect(policy,{}))
})
test('match only 1 USD or 100 INR',()=>{
  const b=resource('oci_budget_budget',{amount:1,reset_period:'MONTHLY',targets:['root']})
  inspect(b,{tenancy:'root',billingCurrency:'USD',budgetAmount:1})
  assert.throws(()=>inspect(b,{tenancy:'root',billingCurrency:'INR',budgetAmount:1}))
  b.change.after.amount=100
  inspect(b,{tenancy:'root',billingCurrency:'INR',budgetAmount:100})
  assert.throws(()=>inspect(b,{tenancy:'root',billingCurrency:'USD',budgetAmount:100}))
  b.change.after.amount=99
  assert.throws(()=>inspect(b,{tenancy:'root',billingCurrency:'INR',budgetAmount:99}))
})
const plan={format_version:'1.2',complete:true,errored:false,resource_changes:[disk]}
test('read positive data plan and enforce exact quantities',()=>{
  assert.equal(evaluate(plan,evidence(attestation,'data',commit)).create,1)
  for(const p of [{complete:false},{resource_changes:[]},{resource_changes:[disk,disk]},
    {resource_drift:[disk]},{resource_changes:[resource('oci_database_db_system',{})]}])
    assert.throws(()=>evaluate({...plan,...p},attestation))
})
test('reject invalid or expired attestations',()=>{
  for(const change of [{measuredAt:new Date(now-3600001).toISOString()},{measuredAt:new Date(now+1).toISOString()},
    {pricingVerified:false},{monthlyUSD:1},{usageVerified:null},{commit:'wrong'},{approvedCounts:{}}])
    assert.throws(()=>evidence({...attestation,...change},'data',commit,now))
})
test('deny replacements, deletes, high performance, unknown or oversized disks',()=>{
  for(const actions of [['delete'],['create','delete'],['delete','create'],['forget']])
    assert.throws(()=>inspect({...disk,change:{...disk.change,actions}},attestation))
  for(const size of [undefined,0,101,Infinity]) assert.throws(()=>inspect(resource('oci_core_volume',{size_in_gbs:size,vpus_per_gb:10}),attestation))
  assert.throws(()=>inspect(resource('oci_core_volume',{size_in_gbs:50,vpus_per_gb:20}),attestation))
})
test('A1 only, private access and metering',()=>{
  const e={...attestation,ocpuHours:1500,memoryHours:9000,privateSubnet:'private',hostNSG:'host',image:'arm'}
  const nic={assign_public_ip:'false',subnet_id:'private',nsg_ids:['host']}
  const vm={shape:'VM.Standard.A1.Flex',shape_config:[{ocpus:2,memory_in_gbs:12}],
    source_details:[{boot_volume_size_in_gbs:'50',boot_volume_vpus_per_gb:10,source_type:'image',source_id:'arm'}],
    create_vnic_details:[nic],instance_options:[{are_legacy_imds_endpoints_disabled:true}],is_pv_encryption_in_transit_enabled:true}
  inspect(resource('oci_core_instance',vm),e)
  for(const change of [{shape:'paid'},{shape_config:[{ocpus:4,memory_in_gbs:24}]},
    {create_vnic_details:[{...nic,assign_public_ip:'true'}]},{instance_options:[]}])
    assert.throws(()=>inspect(resource('oci_core_instance',{...vm,...change}),e))
  assert.throws(()=>inspect(resource('oci_core_instance',vm),{...e,memoryHours:8927}))
})
test('no public SSH, DB, app, Redis, or public VM NSG',()=>{
  const rule=(port,nsg='lb')=>({...resource('oci_core_network_security_group_security_rule',
    {direction:'INGRESS',protocol:'6',stateless:false,network_security_group_id:nsg,source:'0.0.0.0/0',
      tcp_options:[{destination_port_range:[{min:port,max:port}]}]}),name:'public'})
  inspect(rule(443),{lbNSG:'lb'})
  for(const n of [22,5432,3000,5055,6379]) assert.throws(()=>inspect(rule(n),{lbNSG:'lb'}))
  assert.throws(()=>inspect(rule(443,'host'),{lbNSG:'lb'}))
  assert.throws(()=>inspect(resource('oci_identity_policy',{statements:['Allow any-user to manage all-resources in tenancy']}),{}))
})
