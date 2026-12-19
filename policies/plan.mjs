import {readFileSync} from 'node:fs'
import {join, resolve} from 'node:path'
import {fileURLToPath} from 'node:url'
import {createHash} from 'node:crypto'
import {isIPv4} from 'node:net'

const limits = {
  foundation: {
    oci_budget_budget:1,oci_budget_alert_rule:1,oci_core_public_ip:1,
    oci_identity_compartment:4, oci_identity_policy:8, oci_core_vcn:1, oci_core_subnet:2,
    oci_core_internet_gateway:1, oci_core_nat_gateway:1, oci_core_service_gateway:1,
    oci_core_route_table:2, oci_core_security_list:2, oci_bastion_bastion:1,
    oci_core_network_security_group:2, oci_core_network_security_group_security_rule:12
  },
  data:{oci_core_volume:1,oci_core_volume_backup_policy:1,oci_core_volume_backup_policy_assignment:1,
    oci_objectstorage_bucket:1,oci_objectstorage_object_lifecycle_policy:1,oci_identity_policy:2,oci_identity_dynamic_group:1},
  workload:{
    oci_monitoring_alarm:2,oci_events_rule:2,oci_ons_notification_topic:1,oci_ons_subscription:1,
    oci_core_instance:1, oci_core_volume_attachment:1, oci_load_balancer_load_balancer:1,
    oci_load_balancer_listener:2, oci_load_balancer_backend:2, oci_load_balancer_backend_set:2
  }
}
function must(value, message) { if (!value) throw Error(message) }
function one(list) { must(Array.isArray(list) && list.length===1, 'Expected exactly one verified value'); return list[0] }
const sha = data => createHash('sha256').update(data).digest('hex')
const bounded = (n,max) => Number.isFinite(n) && n>=0 && n<=max
const ip32 = s => typeof s==='string' && s.endsWith('/32') && isIPv4(s.slice(0,-3))
const web = n => n===80 || n===443

export function evidence(e, root, commit, now=Date.now()) {
  must(Object.hasOwn(limits,root) && e.root===root && /^[0-9a-f]{40}$/.test(commit) && e.commit===commit, 'Evidence root or commit mismatch')
  must(bounded(now-Date.parse(e.measuredAt), 3600000), 'Evidence expired, future-dated or missing')
  must(e.monthlyUSD===0 && e.homeRegionVerified===true && e.quotasVerified===true &&
    e.pricingVerified===true && e.usageVerified===true, 'Unconfirmed pricing, usage, region or quotas')
  for(const type of Object.keys(limits[root])) {
    must(Number.isInteger(e.approvedCounts?.[type]) && bounded(e.approvedCounts[type],limits[root][type]), 'Missing or excessive approved count: '+type)
  }
  return e
}

// Terraform omits literal template text from configuration JSON. Verify both
// the exact reviewed source file and the dependency edge before deferral.
function reviewed(e,path) {
  must(e.reviewedFiles?.[path]===sha(readFileSync(new URL('../terraform/'+path,import.meta.url))), 'Review source hash for '+path)
}
function refs(expr, ...expected) {
  const list=expr?.references
  return Array.isArray(list) && expected.every(x=>list.includes(x)) &&
    list.every(x=>expected.some(y=>y===x || y.startsWith(x+'.')))
}
function unknown(v) { return v===true || (Array.isArray(v) && v.some(unknown)) }
function created(plan,address) {
  return plan?.resource_changes?.some(r=>r.address===address && r.mode==='managed' && one(r.change.actions)==='create')
}
function deferred(c,e,plan,field,path,module,ref,dependency) {
  if(!unknown(c.change.after_unknown?.[field])) return false
  must(one(c.change.actions)==='create' && c.change.before==null && created(plan,dependency), 'Only same-plan creates may defer '+field)
  const root=plan.configuration?.root_module
  const cfg=module?root?.module_calls?.[module]?.module:root
  const address=(module?'module.'+module+'.':'')+c.type+'.'+c.name
  must(c.address===address+(c.index===undefined?'':'['+JSON.stringify(c.index)+']'), 'Unexpected computed address')
  const r=one(cfg?.resources?.filter(x=>x.type===c.type && x.name===c.name))
  const expr=field==='topic_id' && c.type==='oci_events_rule'?one(one(r.expressions.actions).actions).topic_id:r.expressions?.[field]
  must(refs(expr,...ref),'Unexpected references for '+field)
  reviewed(e,path)
  return true
}
function budget(e) {
  return (e.billingCurrency==='USD' && e.budgetAmount===1) ||
    (e.billingCurrency==='INR' && e.budgetAmount===100)
}
export function inspect(c,e,plan) {
  const a=c.change.after, t=c.type
  const check=(ok,why)=>must(ok,t+': '+why)
  check(a && !c.change.importing && !c.previous_address && ['create','update','no-op'].includes(one(c.change.actions)), 'Removal, move, import, replacement or unknown action prohibited')
  const later=(...args)=>deferred(c,e,plan,...args)
  const net=(key,target,attribute='id')=>later(key,'modules/network/main.tf','network',[target+'.'+attribute],'module.network.'+target)
  if(t==='oci_budget_budget') check(budget(e) && Number(a.amount)===e.budgetAmount && a.reset_period==='MONTHLY' && e.tenancy && one(a.targets)===e.tenancy,'Unverified currency or budget')
  if(t==='oci_budget_alert_rule') check(budget(e) && a.type==='ACTUAL' && Number(a.threshold)===e.budgetAmount && a.threshold_type==='ABSOLUTE' && a.recipients && sha(a.recipients)===e.emailSHA256,'Budget alert mismatch')
  if(t==='oci_core_public_ip') check(c.name==='egress' && a.lifetime==='RESERVED' && (c.change.actions[0]==='create' ? !a.private_ip_id : (e.reservedIP && a.id===e.reservedIP)), 'Unexpected public IP')
  if(t==='oci_core_nat_gateway') check(c.name==='private' && !a.block_traffic &&
    (net('public_ip_id','oci_core_public_ip.egress') || (e.reservedIP && a.public_ip_id===e.reservedIP)), 'NAT requires the approved reserved IP')
  if(t==='oci_ons_subscription') check(a?.protocol==='EMAIL' && a.endpoint && sha(a.endpoint)===e.emailSHA256,'Unexpected notification destination')
  if(t==='oci_ons_subscription') check(later('topic_id','workload/health.tf',null,['oci_ons_notification_topic.health.id'],'oci_ons_notification_topic.health') ||
    (e.topic && a.topic_id===e.topic),'Unexpected subscription topic')
  if(t==='oci_core_volume_backup_policy_assignment') {
    for(const [field,target,id] of [['asset_id','oci_core_volume.data',e.volume],['policy_id','oci_core_volume_backup_policy.daily',e.backupPolicy]]) {
      check(later(field,'data/backups.tf',null,[target+'.id'],target) || (id && a[field]===id),'Unexpected backup assignment')
    }
  }
  if(t==='oci_objectstorage_bucket') {
    check(a.name===e.bucket && a.name && a.access_type==='NoPublicAccess' && a.versioning==='Disabled' && a.storage_tier==='Standard','Unexpected logical bucket')
    const b=plan?.variables?.logical_backup?.value
    const keys=['daily_bytes','state_bytes','headroom_bytes','other_bytes','standard_limit_bytes']
    check(keys.every(k=>Number.isSafeInteger(b?.[k]) && b[k]===e.logical_backup?.[k] && b[k]>=(k==='other_bytes'?0:1)) &&
      b.standard_limit_bytes<=1e10 && 4*b.daily_bytes+b.state_bytes+b.headroom_bytes+b.other_bytes<=b.standard_limit_bytes,'Insufficient verified Standard bytes')
  }
  if(t==='oci_objectstorage_object_lifecycle_policy') {
    const r=one(a.rules)
    check(a.bucket && a.bucket===e.bucket && r.is_enabled===true && r.action==='DELETE' && r.target==='objects' &&
      Number(r.time_amount)===3 && r.time_unit==='DAYS','Incorrect logical backup retention')
  }
  if(t==='oci_identity_dynamic_group') check(c.name==='writer' && e.instance &&
    a.matching_rule==="ALL {instance.id = '"+e.instance+"'}",'Unexpected writer identity')
  if(t==='oci_identity_policy' && e.root==='data') {
    const v=plan.variables, group=v.project.value+'-'+v.environment.value+'-backup-writer'
    const prefix='Allow dynamic-group '+group+' to ', scope=' in compartment id '+v.data_id.value
    const bucket="target.bucket.name='"+e.bucket+"'"
    const expected=c.name==='expiry' ? ['BUCKET_INSPECT','BUCKET_READ','OBJECT_INSPECT','OBJECT_DELETE'].map(p=>
      'Allow service objectstorage-'+v.region.value+' to manage object-family'+scope+" where all {"+bucket+",request.permission='"+p+"'}") :
      [prefix+'inspect objects'+scope+' where '+bucket,prefix+'manage objects'+scope+' where all {'+bucket+",target.object.name='logical/*',request.permission='OBJECT_CREATE'}"]
    check((c.name==='expiry' || (c.name==='writer' && e.instance && v.backup_instance_id?.value===e.instance)) &&
      Array.isArray(a.statements) && a.statements.length===expected.length && expected.every(s=>a.statements.includes(s)), 'Unexpected backup privileges')
  }
  if(t==='oci_monitoring_alarm') {
    const missing=c.name==='missing'
    const query='instance_status[1m]{resourceId = "'+e.instance+'"}.'+(missing?'absent()':'max() > 0')
    check((missing || c.name==='down') && a.is_enabled===true && a.namespace==='oci_compute_infrastructure_health' &&
      a.pending_duration===(missing?'PT10M':'PT5M') && a.severity==='CRITICAL' &&
      (later('query','workload/health.tf',null,['module.host.instance_id'],'module.host.oci_core_instance.app') ||
      (e.instance && a.query===query)), 'Unexpected health query')
    check(later('destinations','workload/health.tf',null,['oci_ons_notification_topic.health.id'],'oci_ons_notification_topic.health') ||
      (e.topic && one(a.destinations)===e.topic), 'Unexpected alarm destination')
  }
  if(t==='oci_events_rule') {
    check(c.name==='lifecycle' && ['stop','terminate'].includes(c.index) && a.is_enabled===true,'Unexpected event rule')
    if(!later('condition','workload/health.tf',null,['module.host.instance_id','each.key'],'module.host.oci_core_instance.app')) {
      const condition=JSON.parse(a.condition), stop=c.index==='stop'
      const kind=stop?'instanceaction':'terminateinstance'
      const expected=['begin','end'].map(phase=>'com.oraclecloud.computeapi.'+kind+'.'+phase)
      check(e.instance && one(condition.data.resourceId)===e.instance && condition.eventType.length===2 &&
        expected.every(x=>condition.eventType.includes(x)), 'Unexpected event condition')
      if(stop) check(JSON.stringify(condition.data.additionalDetails?.instanceActionType)===
        JSON.stringify(['stop','softstop','soft_stop','STOP','SOFTSTOP','SOFT_STOP']), 'Unexpected instance actions')
    }
    const action=one(one(a.actions).actions)
    const pending=c.change.after_unknown?.actions?.[0]?.actions?.[0]?.topic_id
    check(action.action_type==='ONS' && action.is_enabled===true,'Invalid event action')
    if(pending===true) deferred({...c,change:{...c.change,after_unknown:{topic_id:true}}},e,plan,
      'topic_id','workload/health.tf',null,['oci_ons_notification_topic.health.id'],'oci_ons_notification_topic.health')
    else check(e.topic && action.topic_id===e.topic,'Invalid event topic')
  }
  if(t==='oci_core_volume_backup_policy'){
    const schedule=one(a?.schedules)
    const days=Number(schedule.retention_seconds)/86400
    check([1,2,3].includes(days) && schedule.period==='ONE_DAY' && schedule.backup_type==='INCREMENTAL' &&
      !a.destination_region && Number.isInteger(e.otherBackupSlots) && bounded(e.otherBackupSlots,5) &&
      e.otherBackupSlots+days+1<=5,'Backup budget must include other backups and one overlap slot')
  }
  if(t==='oci_core_volume' || t==='oci_core_instance') {
    const vm=t==='oci_core_instance'
    const src=vm?one(a.source_details):a
    const gb=Number(vm?src.boot_volume_size_in_gbs:src.size_in_gbs)
    check(Number.isInteger(gb) && gb>=50 && bounded(e.diskBudgetGB,200) && gb<=e.diskBudgetGB &&
      Number(vm?src.boot_volume_vpus_per_gb:src.vpus_per_gb)===10, 'Disk or performance outside existing verified allocation')
    if(vm) {
      const shape=one(a.shape_config), nic=one(a.create_vnic_details)
      check(a.shape==='VM.Standard.A1.Flex' && bounded(shape.ocpus,2) && shape.ocpus>=1 &&
        bounded(shape.memory_in_gbs,12) && shape.memory_in_gbs>=1 &&
        bounded(e.ocpuHours,1500) && bounded(e.memoryHours,9000) &&
        shape.ocpus*744<=e.ocpuHours && shape.memory_in_gbs*744<=e.memoryHours,
        'A1 shape or 31-day usage exceeds confirmed allocation')
      check([false,'false'].includes(nic.assign_public_ip) && !nic.assign_ipv6ip &&
        nic.subnet_id && nic.subnet_id===e.privateSubnet && one(nic.nsg_ids)===e.hostNSG &&
        a.is_pv_encryption_in_transit_enabled===true &&
        one(a.instance_options).are_legacy_imds_endpoints_disabled===true, 'Private network or metadata controls missing')
      check(src.source_type==='image' && src.source_id && src.source_id===e.image, 'Unapproved image')
    }
  }
  if(t==='oci_core_volume_attachment') check(a.is_shareable===false && a.is_pv_encryption_in_transit_enabled===true && a.volume_id && a.volume_id===e.volume, 'Invalid persistence or encryption')
  if(t==='oci_load_balancer_load_balancer') {
    const shape=one(a.shape_details)
    check(a.shape==='flexible' && shape.minimum_bandwidth_in_mbps===10 && shape.maximum_bandwidth_in_mbps===10 &&
      one(a.network_security_group_ids)===e.lbNSG && one(a.subnet_ids)===e.publicSubnet, 'Unapproved LB size or network')
  }
  if(t==='oci_load_balancer_listener') check(web(a.port) && a.protocol==='TCP','Invalid listener')
  if(t==='oci_load_balancer_backend') {
    check(web(a.port),'Unexpected backend port')
    if(later('ip_address','modules/ingress/main.tf','ingress',['var.backend_ip'],'module.host.oci_core_instance.app')) {
      reviewed(e,'workload/main.tf')
      check(c.name==='private_host' && refs(plan.configuration.root_module.module_calls.ingress.expressions?.backend_ip,'module.host.private_ip'),'Invalid backend source')
    } else check(isIPv4(a.ip_address) && a.ip_address===e.hostIP,'Invalid backend')
  }
  if(t==='oci_load_balancer_backend_set') check(web(one(a.health_checker).port),'Invalid health check')
  if(t==='oci_identity_policy' && e.root!=='data') {
    const pending=later('statements','foundation/iam.tf',null,['var.groups','each.key','each.value'],'oci_identity_compartment.project')
    if(pending) check(c.name==='roles' && ['discovery','planner','workload','storage','backup','recovery','operator'].includes(c.index),'Unknown role')
    else check(a.statements?.length,'Missing IAM statements')
    for(const s of a.statements??[]) if(s!=null || !pending) check(/^allow group id ocid1\.group\.[\w.-]+ to (inspect|read|use|manage) [\w-]+ in compartment /i.test(s) &&
      !/(manage|use|read) all-resources|any-user|in tenancy|\*/i.test(s) && Array.isArray(e.iamSHA256) && e.iamSHA256.includes(sha(s)), 'Unexpected IAM statement')
  }
  if(t==='oci_bastion_bastion') check(ip32(one(a.client_cidr_block_allow_list)) && a.client_cidr_block_allow_list[0]===e.adminCIDR, 'Unapproved Bastion source')
  if(t==='oci_core_subnet') check(['private','public'].includes(c.name) && a.prohibit_public_ip_on_vnic===(c.name==='private') && a.cidr_block===e[c.name+'CIDR'], 'Subnet mismatch')
  if(t==='oci_core_security_list') {
    check(!JSON.stringify(c.change.after_unknown?.ingress_security_rules??false).includes('true') && !a.ingress_security_rules?.length, 'Security list ingress')
    for(const r of a.egress_security_rules??[]) check(r.protocol==='6' && r.destination===e.privateCIDR && one(r.tcp_options).min===22 && one(r.tcp_options).max===22, 'Security list egress')
  }
  if(t==='oci_core_network_security_group_security_rule') {
    const udp=c.name==='udp_out', port=one(one(udp?a.udp_options:a.tcp_options).destination_port_range)
    const n=port.min
    check(port.max===n && a.protocol===(udp?'17':'6') && a.stateless===false, 'Invalid protocol, range or state')
    const incoming=a.direction==='INGRESS'
    const rules={
      public:incoming && web(n) && a.source==='0.0.0.0/0',
      from_lb:incoming && web(n) && a.source_type==='NETWORK_SECURITY_GROUP',
      ssh:incoming && n===22 && (net('source','oci_bastion_bastion.admin','private_endpoint_ip_address') || (ip32(a.source) && a.source===e.bastionCIDR)),
      to_host:!incoming && web(n) && a.destination_type==='NETWORK_SECURITY_GROUP',
      tcp_out:!incoming && ((n===53 && a.destination==='169.254.169.254/32') ||
        (a.destination==='0.0.0.0/0' && (n===443 || ([8084,8086].includes(n) && n===e.feedPort)))),
      udp_out:!incoming && [53,123].includes(n) && a.destination==='169.254.169.254/32'
    }
    check(['EGRESS','INGRESS'].includes(a.direction) && rules[c.name]===true, 'Unapproved network rule or unresolved Bastion endpoint')
    const owner=['public','to_host'].includes(c.name)?e.lbNSG:e.hostNSG
    const target=['public','to_host'].includes(c.name)?'lb':'host'
    check(net('network_security_group_id','oci_core_network_security_group.'+target) || (owner && a.network_security_group_id===owner), 'Unknown or incorrect NSG owner')
    if(c.name==='from_lb') check(net('source','oci_core_network_security_group.lb') || (e.lbNSG && a.source===e.lbNSG),'Unknown LB source')
    if(c.name==='to_host') check(net('destination','oci_core_network_security_group.host') || (e.hostNSG && a.destination===e.hostNSG),'Unknown host target')
  }
}

export function evaluate(plan,e) {
  must(/^1\./.test(plan.format_version) && plan.errored===false && plan.complete===true &&
    !plan.deferred_changes?.length && !plan.resource_drift?.length && Array.isArray(plan.resource_changes),
    'Incomplete plan, drift or unsupported format')
  const counts={}, actions={create:0,update:0,'no-op':0}
  if(e.root==='foundation') must(plan.variables?.billing_currency?.value===e.billingCurrency &&
    plan.variables?.budget_amount?.value===e.budgetAmount && budget(e),'Budget inputs mismatch')
  for(const c of plan.resource_changes) {
    if(c.mode==='data' && ['read','no-op'].includes(one(c.change.actions))) continue
    must(c.mode==='managed' && c.provider_name==='registry.terraform.io/oracle/oci' &&
      Object.hasOwn(limits[e.root],c.type),'Unsupported provider or resource')
    counts[c.type]=(counts[c.type]??0)+1
    inspect(c,e,plan)
    actions[c.change.actions[0]]++
  }
  for(const type of Object.keys(limits[e.root])) must((counts[type]??0)===e.approvedCounts[type],'Unexpected resource count: '+type)
  must(Object.keys(counts).length,'Empty inventory')
  return actions
}

if(resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  const [root,dir,mode]=process.argv.slice(2)
  const load=name=>readFileSync(join(dir,name))
  const raw=load('evidence.json')
  must(sha(raw)===process.env.EVIDENCE_SHA256,'Evidence digest mismatch')
  const e=evidence(JSON.parse(raw),root,process.env.GITHUB_SHA)
  must(sha(load('backend.hcl'))===e.backendSHA256 && sha(load('terraform.tfvars.json'))===e.inputsSHA256,'Backend or inputs changed')
  if(mode==='--evaluate') console.log('Zero-cost attestation and plan policy passed', evaluate(JSON.parse(readFileSync(0)),e))
}
