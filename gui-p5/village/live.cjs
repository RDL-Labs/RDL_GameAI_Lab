// Local spectator only: node gui-p5/village/live.cjs outputs/.../new-run
// The Julia process owns live.ndjson. Only expose complete lines.
'use strict';
const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const packetBytes=512*1024;
function liveServer(directory){
  const log=path.resolve(directory,'live.ndjson');
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8')
    .replace('<script src="outing-data.js"></script>','<script src="live.js"></script>');
  const assets=new Set(['/village.css',...Array.from(html.matchAll(/<script src="([^"]+)"/g),m=>'/'+m[1])]);
  const server=http.createServer((req,res)=>{
    function respond(code,type,data){
      res.writeHead(code,{'Content-Type':type,'Cache-Control':'no-store',
        'X-Content-Type-Options':'nosniff','Cross-Origin-Resource-Policy':'same-origin'});
      res.end(data);
    }
    const reject=code=>respond(code,'text/plain','');
    if(req.method!=='GET'||req.headers.host!=='127.0.0.1:'+server.address().port)return reject(403);
    if(req.url==='/')return respond(200,'text/html; charset=utf-8',html);
    if(req.url==='/favicon.ico')return reject(204);
    if(assets.has(req.url)){
      const mime=req.url.endsWith('.css')?'text/css':'text/javascript';
      return fs.readFile(path.join(__dirname,req.url),(error,data)=>
        error?reject(404):respond(200,mime+'; charset=utf-8',data));
    }
    const match=/^\/frames\?offset=(\d{1,15})$/.exec(req.url);
    if(!match)return reject(404);
    const offset=Number(match[1]);
    let fd;
    try{
      fd=fs.openSync(log,'r');
      const left=fs.fstatSync(fd).size-offset;
      if(left<0)return reject(409);
      if(!left)return reject(204);
      const packet=Buffer.allocUnsafe(Math.min(left,packetBytes));
      const count=fs.readSync(fd,packet,0,packet.length,offset);
      const end=packet.subarray(0,count).lastIndexOf(10)+1;
      if(!end)return reject(count===packetBytes?413:204);
      respond(200,'application/x-ndjson',packet.subarray(0,end));
    }catch(error){
      reject(error.code==='ENOENT' && !offset?204:500);
    }finally{if(fd!==undefined)fs.closeSync(fd);}
  });
  return server;
}
if(require.main===module){
  if(process.argv.length!==3)throw Error('Expected one village run directory');
  const server=liveServer(process.argv[2]);
  server.listen(0,'127.0.0.1',()=>console.log('http://127.0.0.1:'+server.address().port+'/'));
}
module.exports={liveServer};
