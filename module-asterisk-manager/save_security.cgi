#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save security settings (fail2ban / logger / pjsip)

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('security') || &error($text{'eacl'});

my $jail = $config{'fail2ban_jail'} || 'asterisk';

if ($in{'form'} eq 'fail2ban') {
	&fail2ban_installed() || &error($text{'sec_nofail2ban'});
	&error(&text('index_invalid', $text{'sec_bantime'}))
		if ($in{'bantime'} ne '' && $in{'bantime'} !~ /^[0-9]+(s|m|h|d)?$/);
	&error(&text('index_invalid', $text{'sec_findtime'}))
		if ($in{'findtime'} ne '' && $in{'findtime'} !~ /^[0-9]+(s|m|h|d)?$/);
	&error(&text('index_invalid', $text{'sec_maxretry'}))
		if ($in{'maxretry'} ne '' && !&valid_int($in{'maxretry'}, 1, 100));
	&f2b_write_jail($jail, {
		'enable' => $in{'enable'} eq '1',
		'bantime' => $in{'bantime'},
		'findtime' => $in{'findtime'},
		'maxretry' => $in{'maxretry'},
		'logpath' => $in{'logpath'},
		});
	&f2b_add_filter_regex()
		if ($in{'addregex'} && !&f2b_filter_has_pjsip());
	&f2b_reload();
	&redirect("security.cgi?saved=1");
	}
elsif ($in{'form'} eq 'logger') {
	if ($in{'enablesec'} && !&logger_has_security()) {
		&logger_enable_security();
		&logger_reload() if ($in{'loggerreload'});
		}
	&redirect("security.cgi?saved=1");
	}
elsif ($in{'form'} eq 'pjsip') {
	&error(&text('index_invalid', $text{'sec_scan_count'}))
		if (!&valid_int($in{'scancount'}, 1, 10000));
	&error(&text('index_invalid', $text{'sec_scan_period'}))
		if (!&valid_int($in{'scanperiod'}, 1, 86400));
	&set_pjsip_scan_settings($in{'scancount'}, $in{'scanperiod'});
	&redirect("security.cgi?saved=1");
	}
&redirect("security.cgi");
