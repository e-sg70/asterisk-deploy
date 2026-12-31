#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete a conference

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('conferences') || &error($text{'eacl'});

my $name = $in{'name'};
&error($text{'conf_ename'}) if (!&valid_id($name));
&error(&text('conf_enoexists', &html_escape($name)))
	if (!defined(&get_conference($name)));
&error($text{'rec_needconfirm'}) if ($in{'confirm'} ne 'confirm');

&delete_conference($name);
&redirect("list_conferences.cgi?deleted=".&urlize($name));
