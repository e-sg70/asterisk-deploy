#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save an internal PJSIP endpoint

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('endpoints') || &error($text{'eacl'});

my $id = $in{'id'};
if ($in{'create'}) {
	&error($text{'ep_eid'}) if (!&valid_id($id));
	my @secs = &parse_ast_config($config{'config_file'});
	&error($text{'ep_eexists'})
		if (&find_section(\@secs, $id, 'endpoint'));
	}
else {
	&error($text{'ep_eid'}) if (!&valid_id($id));
	my @secs = &parse_ast_config($config{'config_file'});
	&error($text{'ep_enoexists'})
		if (!&find_section(\@secs, $id, 'endpoint'));
	}
if ($in{'password'} eq '' && $in{'create'}) {
	&error($text{'ep_epass'});
	}
if ($in{'password'} ne '' && length($in{'password'}) < 6) {
	&error($text{'ep_epass2'});
	}
&error(&text('index_invalid', $text{'ep_codecs'}))
	if (!&valid_codecs($in{'codecs'}));
&error(&text('index_invalid', $text{'ep_maxcontacts'}))
	if ($in{'max_contacts'} ne '' && !&valid_int($in{'max_contacts'}, 0, 500));
&error(&text('index_invalid', $text{'ep_qualify'}))
	if ($in{'qualify'} ne '' && !&valid_int($in{'qualify'}, 0, 3600));
foreach my $b ('rtp_symmetric', 'force_rport', 'rewrite_contact',
	       'direct_media') {
	$in{$b} = $in{$b} eq '1' ? 'yes' : 'no';
	}

&save_endpoint({ 'id' => $id,
	    'create' => $in{'create'},
	    'context' => $in{'context'},
	    'callerid' => $in{'callerid'},
	    'codecs' => $in{'codecs'},
	    'transport' => $in{'transport'},
	    'dtmf' => $in{'dtmf'},
	    'username' => $in{'create'} || !$in{'oldid'} ? $id : $id,
	    'password' => $in{'password'},
	    'max_contacts' => $in{'max_contacts'},
	    'qualify' => $in{'qualify'},
	    'rtp_symmetric' => $in{'rtp_symmetric'},
	    'force_rport' => $in{'force_rport'},
	    'rewrite_contact' => $in{'rewrite_contact'},
	    'direct_media' => $in{'direct_media'},
	    'media_encryption' => $in{'media_encryption'},
	    });

&redirect("list_endpoints.cgi?saved=".&urlize($id));
