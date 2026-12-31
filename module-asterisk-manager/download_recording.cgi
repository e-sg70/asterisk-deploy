#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Download a recording

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('recordings') || &error($text{'eacl'});

my $file = $in{'file'};
my $dir = &recordings_dir();
&error(&text('rec_eescape')) if ($file !~ /^\Q$dir\E/);
&error(&text('rec_enoexists', &html_escape($file))) if (!-f $file);
my $name = ($file =~ /([^\/]+)$/)[0];

my $data = &read_file_contents($file);
print "Content-Type: application/octet-stream\n";
print "Content-Disposition: attachment; filename=".&urlize($name)."\n";
print "Content-Length: ".length($data)."\n\n";
print $data;
