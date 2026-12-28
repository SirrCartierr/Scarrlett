"""Exercise the Swift RPC transport on a private Unix socket without Discord."""
import json, pathlib, socket, struct, subprocess, tempfile
with tempfile.TemporaryDirectory(dir="/tmp") as root:
    source = pathlib.Path("Sources/Presence.swift").read_text()
    actor = source[source.index("actor DiscordPipe"):]
    actor = actor.replace('[NSTemporaryDirectory(), "/tmp"]', '["'+root+'"]')
    path = pathlib.Path(root)/"test.swift"
    path.write_text('import Foundation\nimport Darwin\n'+actor+'''
@main struct Probe {
  static func main() async {
    let pipe = DiscordPipe()
    for payload in [Data(#"{"type":2}"#.utf8), nil] {
      let result = await pipe.update("123456789012345678", payload)
      precondition(result)
    }
    await pipe.close()
  }
}
''')
    subprocess.run(["swiftc","-parse-as-library",str(path),"-o",root+"/test"],check=True)
    with socket.socket(socket.AF_UNIX) as server:
        server.bind(root+"/discord-ipc-0")
        server.listen()
        server.settimeout(10)
        proc=subprocess.Popen([root+"/test"])
        client,_=server.accept()
        with client,client.makefile("rb") as stream:
            for i in range(3):
                op,length=struct.unpack("<II",stream.read(8))
                request=json.loads(stream.read(length))
                if not i:
                    assert op==0 and request["v"]==1
                    answer={"evt":"READY"}
                else:
                    assert op==1 and request["cmd"]=="SET_ACTIVITY"
                    assert request["args"]["activity"]==({"type":2} if i==1 else None)
                    answer={"nonce":request["nonce"]}
                data=json.dumps(answer).encode()
                client.sendall(struct.pack("<II",1,len(data))+data)
        assert proc.wait(timeout=5)==0
        print("PASS local Discord IPC handshake, activity acknowledgement and clear")
