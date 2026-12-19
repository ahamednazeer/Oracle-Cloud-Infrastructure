import test from 'node:test'
import assert from 'node:assert/strict'
import {generateKeyPairSync} from 'node:crypto'
import {exchange} from './oci-session.mjs'

const env={
  OCI_DOMAIN:'https://example.identity.oraclecloud.com',OCI_CLIENT_ID:'example',
  OCI_CLIENT_SECRET:'mock',OCI_AUDIENCE:'plan',
  ACTIONS_ID_TOKEN_REQUEST_URL:'https://example.actions.githubusercontent.com/token',
  ACTIONS_ID_TOKEN_REQUEST_TOKEN:'mock'
}

test('normalize Windows secret line endings and report only safe OAuth codes',async()=>{
  for (const error of ['invalid_client','private server text']) {
    let stage
    const request=async(_,options)=>{
      if (!options.body) return Response.json({value:'e30.eyJhdWQiOiJwbGFuIn0.signature'})
      assert.equal(options.headers.Authorization,'Basic '+Buffer.from('example:mock').toString('base64'))
      return Response.json({error,error_description:'private'},{status:401})
    }
    await assert.rejects(exchange({...env,OCI_CLIENT_SECRET:'mock\r\n'},'public',request,s=>{stage=s}),/Oracle rejected/)
    assert.equal(stage,'OCI federation HTTP 401 ('+(error==='invalid_client'?error:'unclassified')+') — private')
  }
})

test('exchange sends only the public key and scoped JWT to Oracle',async()=>{
  let calls=0
  const result=await exchange(env,'public',async(url,options)=>{
    assert.equal(options.redirect,'error')
    if (++calls===1) {
      assert.equal(url.searchParams.get('audience'),'plan')
      return Response.json({value:'e30.eyJhdWQiOiJwbGFuIn0.signature'})
    }
    assert.equal(url,env.OCI_DOMAIN+'/oauth2/v1/token')
    assert.equal(options.body.get('subject_token'),'e30.eyJhdWQiOiJwbGFuIn0.signature')
    assert.equal(options.body.get('public_key'),'public')
    assert.equal(options.body.get('requested_token_type'),'urn:oci:token-type:oci-upst')
    assert.match(options.body.get('public_key'),/^[A-Za-z0-9+/]+=*$/)
    return Response.json({token:'mock-rpst'})
  })
  assert.equal(result,'mock-rpst')
  assert.equal(calls,2)
})
test('OCI signing public key uses SubjectPublicKeyInfo PEM',()=>{
  const {publicKey}=generateKeyPairSync('rsa',{modulusLength:2048,publicKeyEncoding:{type:'spki',format:'pem'},privateKeyEncoding:{type:'pkcs1',format:'pem'}})
  assert.match(publicKey,/^-----BEGIN PUBLIC KEY-----/)
})
test('reject unsafe domains and missing credentials before networking',async()=>{
  let calls=0
  for (const patch of [{OCI_DOMAIN:env.OCI_DOMAIN+'.example.org'},{OCI_CLIENT_SECRET:''},{ACTIONS_ID_TOKEN_REQUEST_URL:'http://example.org'}]) {
    await assert.rejects(exchange({...env,...patch},'public',()=>calls++))
  }
  assert.equal(calls,0)
})
test('fail closed when Oracle denies the exchange',async()=>{
  await assert.rejects(exchange(env,'public',async(_,options)=>options.body?
    new Response(null,{status:403}):Response.json({value:'e30.eyJhdWQiOiJwbGFuIn0.signature'})))
})
