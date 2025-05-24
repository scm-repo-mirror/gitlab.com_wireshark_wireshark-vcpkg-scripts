#!/bin/bash

asciidoctor_dir=$( realpath "$( dirname "$0" )/../asciidoctor" )
this=$( basename "$0" )
exec "$asciidoctor_dir/bin/ruby" "$asciidoctor_dir/bin/$this" "$@"
