import socket
import os
import threading
import sys
import json
import struct

SERVER_PORT = 8888
DOWNLOAD_FOLDER = os.path.join(os.path.expanduser("~"), "Downloads", "YegnShare")

class WindowsReceiver:
    def __init__(self):
        self.server_socket = None
        self.running = False
        self.clients = []
        
    def start_server(self):
        os.makedirs(DOWNLOAD_FOLDER, exist_ok=True)
        self.server_socket = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.server_socket.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.server_socket.bind(('0.0.0.0', SERVER_PORT))
        self.server_socket.listen(5)
        self.running = True
        
        print(f"[+] YegnShare Receiver started on port {SERVER_PORT}")
        print(f"[+] Files will be saved to: {DOWNLOAD_FOLDER}")
        print("[+] Waiting for connections...")
        
        while self.running:
            try:
                client_socket, address = self.server_socket.accept()
                print(f"[+] Connection from {address}")
                self.clients.append(client_socket)
                thread = threading.Thread(target=self.handle_client, args=(client_socket, address))
                thread.daemon = True
                thread.start()
            except Exception as e:
                if self.running:
                    print(f"[-] Error: {e}")
                    
    def handle_client(self, client_socket, address):
        try:
            data = b''
            while True:
                chunk = client_socket.recv(4096)
                if not chunk:
                    break
                data += chunk
                if len(data) > 8:
                    try:
                        total_len = struct.unpack('>I', data[:4])[0]
                        if len(data) >= total_len + 4:
                            break
                    except:
                        pass
                        
            if len(data) >= 8:
                byte_data = bytearray(data)
                total_len = struct.unpack('>I', byte_data[:4])[0]
                file_name_len = struct.unpack('>I', byte_data[4:8])[0]
                
                file_name_bytes = data[8:8 + file_name_len]
                file_name = file_name_bytes.decode('utf-8')
                
                file_data = data[8 + file_name_len:]
                file_path = os.path.join(DOWNLOAD_FOLDER, file_name)
                
                with open(file_path, 'wb') as f:
                    f.write(file_data)
                    
                size_mb = len(file_data) / (1024 * 1024)
                print(f"[+] Received: {file_name} ({size_mb:.2f} MB)")
                print(f"[+] Saved to: {file_path}")
                client_socket.send(b"OK")
            else:
                print("[-] Invalid data received")
                
        except Exception as e:
            print(f"[-] Error handling client: {e}")
        finally:
            client_socket.close()
            print(f"[-] Connection closed: {address}")
            
    def stop(self):
        self.running = False
        for client in self.clients:
            try:
                client.close()
            except:
                pass
        if self.server_socket:
            self.server_socket.close()
        print("[*] Server stopped")

def get_local_ip():
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except:
        return "127.0.0.1"

if __name__ == "__main__":
    receiver = WindowsReceiver()
    print("=" * 50)
    print("  YegnShare - Windows File Receiver")
    print("=" * 50)
    print(f"[*] Your IP Address: {get_local_ip()}")
    print(f"[*] Port: {SERVER_PORT}")
    print("=" * 50)
    
    try:
        receiver.start_server()
    except KeyboardInterrupt:
        print("\n[*] Shutting down...")
        receiver.stop()
