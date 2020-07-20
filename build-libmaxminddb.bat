set LIBMAXMINDDB_VERSION=1.3.2-2
vcpkg remove libmaxminddb:x86-windows libmaxminddb:x64-windows
vcpkg install libmaxminddb:x86-windows libmaxminddb:x64-windows
vcpkg export libmaxminddb:x86-windows --output=libmaxminddb-%LIBMAXMINDDB_VERSION%-win32ws --zip
vcpkg export libmaxminddb:x64-windows --output=libmaxminddb-%LIBMAXMINDDB_VERSION%-win64ws --zip
