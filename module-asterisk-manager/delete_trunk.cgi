#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete a PJSIP trunk

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('trunks') || &error($text{'eacl'});

my $id = $in{'id'};
&error($text{'trunk_enoexists'}) if (!&valid_id($id));
&delete_trunk($id);

&redirect("list_trunks.cgi?deleted=".&urlize($id));
