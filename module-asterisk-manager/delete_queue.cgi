#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete a queue

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('queues') || &error($text{'eacl'});

my $name = $in{'name'};
&error($text{'q_ename'}) if (!&valid_id($name));
&error(&text('q_enoexists', &html_escape($name)))
	if (!defined(&get_queue($name)));
&error($text{'rec_needconfirm'}) if ($in{'confirm'} ne 'confirm');
&delete_queue($name);
&redirect("queues.cgi?deleted=".&urlize($name));
