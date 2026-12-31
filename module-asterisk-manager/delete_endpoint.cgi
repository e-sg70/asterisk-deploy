#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete an internal PJSIP endpoint

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('endpoints') || &error($text{'eacl'});

my $id = $in{'id'};
&error($text{'ep_enoexists'}) if (!&valid_id($id));
&delete_endpoint($id);

&redirect("list_endpoints.cgi?deleted=".&urlize($id));
