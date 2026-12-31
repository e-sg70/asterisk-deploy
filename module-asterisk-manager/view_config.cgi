#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Download an asterisk config file

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('configs') || &error($text{'eacl'});

my $file = $in{'file'};
my @configs = &list_ast_configs();
my ($found) = grep { $_->[0] eq $file } @configs;
&error(&text('cfg_efile', &html_escape($file))) if (!$found);

my $out = &read_file_contents($file);
print "Content-Type: application/octet-stream\n";
print "Content-Disposition: attachment; filename=".
      &urlize(($file =~ /([^\/]+)$/)[0])."\n";
print "Content-Length: ".length($out)."\n\n";
print $out;
