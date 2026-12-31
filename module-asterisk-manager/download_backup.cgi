#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Download a backup

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('backup') || &error($text{'eacl'});

my $dir = &backup_dir();
my $file = $in{'file'};
&error(&text('bkp_enoexists', &html_escape($file)))
	if ($file !~ /^\Q$dir\E/ || !-f $file);
my $name = ($file =~ /([^\/]+)$/)[0];
my $data = &read_file_contents($file);
print "Content-Type: application/x-tgz\n";
print "Content-Disposition: attachment; filename=".&urlize($name)."\n";
print "Content-Length: ".length($data)."\n\n";
print $data;
