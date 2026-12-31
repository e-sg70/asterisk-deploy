#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save a voicemail box

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('voicemail') || &error($text{'eacl'});

my $context = $in{'context'} ne '' ? $in{'context'} : 'default';
my $mailbox = $in{'mailbox'};

if ($in{'create'}) {
	&error($text{'vm_emailbox'}) if ($mailbox eq '' ||
					 !&valid_id($mailbox));
	&error(&text('vm_eexists', &html_escape($mailbox)))
		if (defined(&get_voicemail_box($context, $mailbox)));
	}
else {
	&error(&text('vm_enoexists', &html_escape($mailbox)))
		if (!defined(&get_voicemail_box($context, $mailbox)));
	}
&error(&text('index_invalid', $text{'vm_pin'}))
	if ($in{'pin'} ne '' && $in{'pin'} !~ /^\d{3,10}$/);

&save_voicemail_box($context, {
	'create' => $in{'create'},
	'mailbox' => $mailbox,
	'pin' => $in{'pin'} ne '' ? $in{'pin'} : '0000',
	'fullname' => $in{'fullname'},
	'email' => $in{'email'},
	'attach' => $in{'attach'} eq '1' ? 'yes' : 'no',
	'delete' => $in{'delete'} eq '1' ? 'yes' : 'no',
	'tz' => '',
	});

&redirect("voicemail.cgi?context=".&urlize($context).
	  "&saved=".&urlize($mailbox));
