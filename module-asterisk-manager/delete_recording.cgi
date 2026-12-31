#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete one recording

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('recordings') || &error($text{'eacl'});

my $file = $in{'file'};
&recordings_delete($file);

&redirect("recordings.cgi?deleted=".&urlize(($file =~ /([^\/]+)$/)[0]));
