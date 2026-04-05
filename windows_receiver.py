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
            # Read header (first 8 bytes)
            header = self.recv_all(client_socket, 8)
            if not header:
                return
                
            total_len = struct.unpack('>I', header[0:4])[0]
            name_len = struct.unpack('>I', header[4:8])[0]
            
            # Read filename
            name_bytes = self.recv_all(client_socket, name_len)
            file_name = name_bytes.decode('utf-8')
            
            file_data_len = total_len - name_len
            file_path = os.path.join(DOWNLOAD_FOLDER, file_name)
            
            print(f"[+] Receiving: {file_name} ({file_data_len / (1024*1024):.2f} MB)")
            
            received_bytes = 0
            with open(file_path, 'wb') as f:
                while received_bytes < file_data_len:
                    chunk_size = min(4096, file_data_len - received_bytes)
                    chunk = client_socket.recv(chunk_size)
                    if not chunk:
                        break
                    f.write(chunk)
                    received_bytes += len(chunk)
                    
            if received_bytes == file_data_len:
                print(f"[+] Successfully received: {file_name}")
                client_socket.send(b"OK")
            else:
                print(f"[-] Transfer interrupted: {file_name}")
                
        except Exception as e:
            print(f"[-] Error handling client: {e}")
        finally:
            client_socket.close()
            print(f"[-] Connection closed: {address}")

    def recv_all(self, sock, n):
        data = bytearray()
        while len(data) < n:
            packet = sock.recv(n - len(data))
            if not packet:
                return None
            data.extend(packet)
        return data
            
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
