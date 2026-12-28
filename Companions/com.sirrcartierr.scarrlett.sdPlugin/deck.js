const net = require('node:net')
const arg = key => process.argv[process.argv.indexOf('-'+key)+1]
const deck = new WebSocket('ws://127.0.0.1:'+Number(arg('port')))
const actions = new Map()
const send = obj => { if(deck.readyState===1) deck.send(JSON.stringify(obj)) }
const title = (context,text) => send({event:'setTitle',context,payload:{title:text,target:0}})
const show = () => {
  for(const [ctx,action] of actions) {
    const [state,volume] = status.split(' ')
    title(ctx,status.startsWith("Pair") ? status : action==='toggle' ? state==='Playing'?'Pause':state==='Paused'?'Play':state :
      action==='mute' && volume ? volume==='0'?'Unmute':volume+'%' : action)
  }
}
let socket,status='Offline',pending=''
function connect() {
  socket=net.createConnection({host:'127.0.0.1',port:49371})
  socket.on('connect',()=>{pending='';const pin=require('node:crypto').randomInt(100000,1000000);status='Pair\n'+pin;show();socket.write('Scarrlett Deck 1 '+pin+'\n')})
  socket.on('data',data=>{
    const lines=(pending+data.toString()).split('\n')
    pending=lines.pop()
    for(const line of lines) if(/^(Playing|Paused) \d+$/.test(line)) status=line
    show()
  })
  socket.on('error',()=>{})
  socket.on('close',()=>{status='Offline';show();setTimeout(connect,3000)})
}
deck.onopen=()=>{send({event:arg('registerEvent'),uuid:arg('pluginUUID')});connect()}
deck.onclose=()=>process.exit(0)
deck.onmessage=({data})=>{
  const {event,action,context}=JSON.parse(data)
  if(event==='willAppear'){actions.set(context,action.split('.').pop());show()}
  if(event==='willDisappear') actions.delete(context)
  if(event==='keyDown' && actions.has(context)){
    if(status.includes(' ') && socket?.writable) socket.write(actions.get(context)+'\n')
    else send({event:'showAlert',context})
  }
}
