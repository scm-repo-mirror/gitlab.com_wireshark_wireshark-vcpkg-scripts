set LIBPCAP_VERSION=1.9.1-1
vcpkg remove libpcap:x86-windows libpcap:x64-windows
vcpkg install libpcap:x86-windows libpcap:x64-windows

rem Not needed for libpcap > 1.9.1
sed -i -e "s,^\(\s*\)\(typedef.*int.*socklen_t\),\1// \2," installed/x64-windows/include/pcap/socket.h
sed -i -e "s,^\(\s*\)\(typedef.*int.*socklen_t\),\1// \2," installed/x86-windows/include/pcap/socket.h
sed -i -e "s,^\(\s*\)\(typedef.*int.*socklen_t\),\1// \2," packages\libpcap_x86-windows\include\pcap\socket.h
sed -i -e "s,^\(\s*\)\(typedef.*int.*socklen_t\),\1// \2," packages\libpcap_x64-windows\include\pcap\socket.h

vcpkg export libpcap:x86-windows --output=libpcap-%LIBPCAP_VERSION%-win32ws --zip
vcpkg export libpcap:x64-windows --output=libpcap-%LIBPCAP_VERSION%-win64ws --zip
