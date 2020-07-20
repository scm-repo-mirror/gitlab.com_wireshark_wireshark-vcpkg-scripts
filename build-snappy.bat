set SNAPPY_VERSION=1.1.7-2
vcpkg remove snappy:x86-windows snappy:x64-windows
vcpkg install snappy:x86-windows snappy:x64-windows
vcpkg export snappy:x86-windows --output=snappy-%SNAPPY_VERSION%-win32ws --zip
vcpkg export snappy:x64-windows --output=snappy-%SNAPPY_VERSION%-win64ws --zip
