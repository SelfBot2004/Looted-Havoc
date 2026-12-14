// Agent 07: isolated mechanical asset QA; does not alter source assets.
function validateManifest(doc) {
  const errors=[], warnings=[], counts=Object.create(null), ids=new Set(), paths=new Set();
  if (!doc || typeof doc!=="object" || !Array.isArray(doc.records) || !doc.counts || typeof doc.counts!=="object") return {errors:["Expected records array and counts object"],warnings,counts};
  for(const [i,r] of doc.records.entries()) {
    if(!r || typeof r!=="object"){errors.push(`Record ${i}: invalid object`);continue;}
    const tag=typeof r.id==="string"?r.id:`record ${i}`;
    if(typeof r.id!=="string"||!r.id.trim())errors.push(`${tag}: missing id`);
    else if(ids.has(r.id))errors.push(`${tag}: duplicate ID`);
    else ids.add(r.id);
    if(typeof r.type!=="string"||!r.type.trim())errors.push(`${tag}: missing type`);
    else counts[r.type]=(counts[r.type]||0)+1;
    if(typeof r.path!=="string"||!r.path||r.path.includes("\\")||r.path.includes(":")||r.path.split("/").some(p=>!p||p==="."||p===".."))errors.push(`${tag}: unsafe relative path`);
    else {const p=r.path.toLowerCase();if(paths.has(p))errors.push(`${tag}: duplicate/case-colliding path ${r.path}`);else paths.add(p);}
    if(r.pixels!==undefined&&(!Array.isArray(r.pixels)||r.pixels.length!==2||r.pixels.some(v=>!Number.isSafeInteger(v)||v<=0)))errors.push(`${tag}: invalid dimensions`);
    if(r.pivot!==undefined&&(!Array.isArray(r.pivot)||r.pivot.length!==2||r.pivot.some(v=>typeof v!=="number"||!Number.isFinite(v)||v<0||v>1)))errors.push(`${tag}: invalid normalized pivot`);
  }
  for(const type of new Set([...Object.keys(doc.counts),...Object.keys(counts)]))if(!Number.isSafeInteger(doc.counts[type])||doc.counts[type] !== (counts[type]||0))errors.push(`${type}: declared ${doc.counts[type]}, observed ${counts[type]||0}`);
  return {errors,warnings,counts};
}

const fs=require("node:fs"), path=require("node:path"), crypto=require("node:crypto");
const args=process.argv.slice(2);
if(!args.length || args.includes("--help")){console.log("Usage: node tools/asset_qa/audit_manifest.cjs MANIFEST.json [RUNTIME_ROOT] [--require-all]");process.exit(args.length?0:2);}
const required=args.includes("--require-all"), positional=args.filter(a=>a!=="--require-all");
if(positional.length>2 || (required&&!positional[1])){console.error("Invalid arguments: --require-all needs a runtime root");process.exit(2);}
let doc;
try{doc=JSON.parse(fs.readFileSync(positional[0],"utf8"));}catch(e){console.error(e.message);process.exit(2);}
const result=validateManifest(doc);
const fileStats={present:0,missing:0,bytes:0,exactDuplicateGroups:[]};
if(positional[1] && !result.errors.length){
  let root;
  try{root=fs.realpathSync(positional[1]);if(!fs.statSync(root).isDirectory())throw Error("Runtime root must be a directory");}catch(e){console.error(e.message);process.exit(2);}
  const hashes=new Map();
  for(const r of doc.records){
    const f=path.resolve(root,r.path);
    let resolved;
    try{resolved=fs.realpathSync(f);}catch(e){if(e.code==="ENOENT"){fileStats.missing++;if(required)result.errors.push(r.id+": missing "+r.path);continue;}result.errors.push(r.id+": "+e.message);continue;}
    const rel=path.relative(root,resolved);
    if(rel===".."||rel.startsWith(".."+path.sep)||path.isAbsolute(rel)){result.errors.push(r.id+": file resolves outside runtime root");continue;}
    try{
      const stat=fs.statSync(resolved);
      if(!stat.isFile()){result.errors.push(r.id+": not a regular file");continue;}
      const b=fs.readFileSync(resolved);fileStats.present++;fileStats.bytes+=b.length;
      if(!b.length){result.errors.push(r.id+": empty file");continue;}
      const hash=crypto.createHash("sha256").update(b).digest("hex");
      if(!hashes.has(hash))hashes.set(hash,[]);hashes.get(hash).push(r.id);
      const ext=path.extname(r.path).toLowerCase();
      if(ext===".png"){
        if(b.length<33||b.subarray(0,8).toString("hex")!=="89504e470d0a1a0a"||b.toString("ascii",12,16)!=="IHDR"){result.errors.push(r.id+": invalid PNG header");continue;}
        const actual=[b.readUInt32BE(16),b.readUInt32BE(20)];
        if(!actual[0]||!actual[1])result.errors.push(r.id+": zero PNG dimension");
        if(r.pixels && actual.some((v,i)=>v!==r.pixels[i]))result.errors.push(r.id+": PNG dimension mismatch "+actual+" expected "+r.pixels);
      }else if(ext===".webp" && (b.length<12||b.toString("ascii",0,4)!=="RIFF"||b.toString("ascii",8,12)!=="WEBP"))result.errors.push(r.id+": invalid WebP header");
      else if(ext===".ogg" && b.toString("ascii",0,4)!=="OggS")result.errors.push(r.id+": invalid Ogg header");
    }catch(e){result.errors.push(r.id+": "+e.message);}
  }
  fileStats.exactDuplicateGroups=[...hashes.values()].filter(a=>a.length>1);
  if(fileStats.exactDuplicateGroups.length)result.warnings.push("Exact duplicates require review; intentional reuse is allowed.");
}
console.log(JSON.stringify({...result,fileStats,manifestOnly:!positional[1],limitations:"Header and exact-byte checks only; no decoding, alpha/visual approval, runtime bindings, or device QA."},null,2));
process.exitCode=result.errors.length?1:0;
