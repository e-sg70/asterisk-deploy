#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save a PJSIP trunk

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('trunks') || &error($text{'eacl'});

my $id = $in{'id'};
if ($in{'create'}) {
	&error($text{'trunk_eid'}) if (!&valid_id($id));
	my @secs = &parse_ast_config($config{'config_file'});
	&error($text{'trunk_eexists'})
		if (&find_section(\@secs, $id, 'endpoint'));
	}
else {
	&error($text{'trunk_eid'}) if (!&valid_id($id));
	my @secs = &parse_ast_config($config{'config_file'});
	&error($text{'trunk_enoexists'})
		if (!&find_section(\@secs, $id, 'endpoint'));
	}
&error($text{'trunk_ehost'}) if (!&valid_host($in{'host'}));
if ($in{'password'} ne '' && length($in{'password'}) < 6) {
	&error($text{'trunk_epass2'});
	}
&error(&text('index_invalid', $text{'trunk_match'}))
	if ($in{'match'} ne '' && !&valid_ip_list($in{'match'}));
&error(&text('index_invalid', $text{'trunk_codecs'}))
	if (!&valid_codecs($in{'codecs'}));
&error(&text('index_invalid', $text{'trunk_regexp'}))
	if ($in{'expiration'} ne '' && !&valid_int($in{'expiration'}, 60, 7200));

&save_trunk({ 'id' => $id,
	 'create' => $in{'create'},
	 'static' => $in{'static'} eq '1',
	 'host' => $in{'host'},
	 'port' => $in{'port'},
	 'context' => $in{'context'},
	 'from_domain' => $in{'from_domain'},
	 'from_user' => $in{'from_user'},
	 'codecs' => $in{'codecs'},
	 'transport' => $in{'transport'},
	 'dtmf' => $in{'dtmf'},
	 'username' => $in{'username'},
	 'password' => $in{'password'},
	 'reguser' => $in{'reguser'},
	 'regserver' => $in{'regserver'},
	 'expiration' => $in{'expiration'},
	 'match' => $in{'match'},
	 'sdp_owner' => $in{'sdp_owner'},
	 });

&redirect("list_trunks.cgi?saved=".&urlize($id));
